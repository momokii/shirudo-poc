#!/usr/bin/env bash
# Registry E2E: build/sign one package, push it to the lab OCI fixture, have
# one or more targets install it through the registry, prove block/unblock,
# and verify each target's TPM evidence.
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

REGISTRY_VM_COUNT="${REGISTRY_VM_COUNT:-2}"
[[ "$REGISTRY_VM_COUNT" =~ ^[0-9]+$ ]] ||
	die "REGISTRY_VM_COUNT must be a positive integer"
REGISTRY_VM_COUNT=$((10#$REGISTRY_VM_COUNT))
((REGISTRY_VM_COUNT >= 1)) || die "REGISTRY_VM_COUNT must be a positive integer"

VM_NAMES=()
if [[ -n "${REGISTRY_VM_NAMES:-}" ]]; then
	read -r -a VM_NAMES <<<"$REGISTRY_VM_NAMES"
else
	for ((i = 1; i <= REGISTRY_VM_COUNT; i++)); do
		VM_NAMES+=("poc-registry-$i")
	done
fi
(( ${#VM_NAMES[@]} >= 1 )) || die "REGISTRY_VM_NAMES must name at least one VM"

require_docker
require_cmd openssl
ensure_checkout
ensure_container
container_running || die "container $CONTAINER is not running; run 'make up'"

PACKAGE_NAME="cve-2026-31431-alg-splice-block"
PACKAGE_VERSION="1.0.0"
PACKAGE_REPO="shirudo/${PACKAGE_NAME}"
REPRO="/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-repro.py"
PROBE="/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-splice-probe.py"
# docker exec runs as root in the lab container
KEYS="/tmp/shirudo-test-vm-private-0/operator-keys/keys"
PAYLOAD=""
REGISTRY_LINES=()

cleanup() {
	local rc=$?
	if [[ "${KEEP_REGISTRY:-0}" != 1 ]]; then
		registry_stop
	fi
	if [[ "${KEEP_VM:-0}" != 1 ]]; then
		local vm
		for vm in "${VM_NAMES[@]}"; do
			VM_NAME="$vm"
			vm_clean
		done
	fi
	log_section "FINAL LAB STATE"
	if [[ "${KEEP_VM:-0}" == 1 ]]; then
		log "target VMs: ${#VM_NAMES[@]} kept (${VM_NAMES[*]})"
	else
		log "target VMs: 0 (cleaned)"
	fi
	if [[ "${KEEP_REGISTRY:-0}" == 1 ]]; then
		log "registry: local fixture left running on port $REGISTRY_PORT"
	else
		log "registry: stopped"
	fi
	exit "$rc"
}
trap cleanup EXIT

log_section "REGISTRY E2E: signed package through OCI"
log "what this test does:"
log "  1. build and sign a .bee package on the operator side"
log "  2. push the package and a signed repository index to a local OCI registry"
log "  3. boot target VMs and make each one pull the package"
log "  4. prove: attack blocked -> uninstall -> original state restored -> TPM verdict"
log "what success looks like:"
log "  each VM: before SAFE/BROKEN + SPLICE_OK -> installed BLOCKED/SPLICE_BLOCKED"
log "           -> uninstalled same as before -> tpm=ok"
log "important limit:"
log "  targets use a direct OCI tag install; signed-index subscription is not exercised"
log "LAB TOPOLOGY:"
log "  operator: Docker container $CONTAINER (build and sign; not a target VM)"
log "  registry: local OCI fixture inside the same container (not a separate VM)"
log "  target VMs: ${#VM_NAMES[@]} (${VM_NAMES[*]})"
log "  target agent: none; each target runs bpm install/uninstall"
log "  application: the reproducer inside each target, not a separate VM"
if [[ "${KEEP_VM:-0}" == 1 ]]; then
	log "  VM count at end: ${#VM_NAMES[@]} target VMs kept; registry kept only with --keep-registry"
else
	log "  VM count at end: 0 target VMs (cleaned); registry is stopped"
fi

mkdir -p "$RESULTS_DIR/registry"
for vm in "${VM_NAMES[@]}"; do
	VM_NAME="$vm"
	log "removing previous registry E2E VM state: $VM_NAME"
	vm_clean
done

log "starting the lab-local OCI registry"
registry_start

for vm in "${VM_NAMES[@]}"; do
	VM_NAME="$vm"
	log "booting target VM $VM_NAME"
	vm_boot
	log "VM $VM_NAME is ready"
done

log_section "STEP 1/4: build and sign the package"
docker exec -e PACKAGE_NAME="$PACKAGE_NAME" -e PACKAGE_VERSION="$PACKAGE_VERSION" \
	-e KEYS="$KEYS" "$CONTAINER" bash -lc '
	set -e
	rm -rf /tmp/registry-pkg /tmp/registry-extract
	cp -a /workspace/shirudo/upatches/kernel-cve /tmp/registry-pkg
	ln -s /workspace/shirudo/vendor /tmp/registry-pkg/vendor
	ln -s /workspace/shirudo/bpf /tmp/registry-pkg/bpf
	printf "# Registry E2E fixture package\n" >/tmp/registry-pkg/README.md
	cd /tmp/registry-pkg
	/workspace/shirudo/tools/shirudo-build/shirudo-build bpm build . \
		--version "$PACKAGE_VERSION" \
		--file "$PACKAGE_NAME.bee" \
		--keys-dir "$KEYS" \
		--vmlinux /workspace/shirudo/vendor/linux/vmlinux.h
	cp "$PACKAGE_NAME-$PACKAGE_VERSION.bee" /results/registry-package.bee
	mkdir -p /tmp/registry-extract
	tar xzf "/results/registry-package.bee" -C /tmp/registry-extract
	UPATCH="/tmp/registry-extract/$PACKAGE_NAME-$PACKAGE_VERSION/upatches/$PACKAGE_NAME.upatch"
	PAYLOAD=$(/workspace/shirudo/shirudo upatch info --json "$UPATCH" | jq -r .payload_sha256)
	printf "%s\n" "$PAYLOAD" >/results/registry-payload.txt
'
PAYLOAD="$(docker exec "$CONTAINER" cat /results/registry-payload.txt)"
[[ -n "$PAYLOAD" ]] || die "could not read package payload digest"

log_section "STEP 2/4: push package and signed index"
docker exec -e PACKAGE_NAME="$PACKAGE_NAME" -e PACKAGE_REPO="$PACKAGE_REPO" \
	-e REGISTRY_PORT="$REGISTRY_PORT" -e KEYS="$KEYS" "$CONTAINER" bash -lc '
	set -e
	export BPM_OCI_SCHEME=http NO_PROXY=127.0.0.1 no_proxy=127.0.0.1
	export REGISTRY_AUTH_FILE=/tmp/absent-auth.json
	unset BPM_OCI_CA_FILE BPM_OCI_USERNAME BPM_OCI_PASSWORD
	/workspace/shirudo/tools/shirudo-build/shirudo-build bpm push \
		/results/registry-package.bee "oci://127.0.0.1:$REGISTRY_PORT/$PACKAGE_REPO" \
		--keys-dir "$KEYS" --new-index
'
for path in "$PACKAGE_REPO/manifests/$PACKAGE_VERSION" "shirudo/bpm-index/manifests/stable"; do
	code="$(docker exec "$CONTAINER" curl -sS -o /dev/null -w '%{http_code}' \
		"http://127.0.0.1:$REGISTRY_PORT/v2/$path" 2>/dev/null || true)"
	[[ "$code" == 200 ]] || die "registry does not serve $path (HTTP $code)"
done
log "registry serves the package and signed index"
log_section "STEP 3/4: targets pull from the registry"

run_nobody() {
	vm_ssh "su -s /bin/sh nobody -c 'python3 $1'"
}

prove_registry_vm() {
	local vm="$1"
	VM_NAME="$vm"
	local prefix="registry/$vm"
	log_section "REGISTRY TARGET: $vm"
	log "what happens on this VM:"
	log "  before install -> bpm install from OCI -> blocked -> bpm uninstall -> restored -> TPM"
	log "the target has its own boot, kernel, vTPM, and registry pull"
	sysctl_out="$(vm_ssh 'sysctl -w crypto.af_alg_restrict=0')"
	assert_contains "$sysctl_out" "crypto.af_alg_restrict = 0" "[$vm] unprivileged AF_ALG is enabled"

	before_repro="$(run_nobody "$REPRO")"
	before_state="$(printf '%s\n' "$before_repro" | grep -E '^(SAFE|BROKEN)$' | tail -1 || true)"
	case "$before_state" in
	SAFE | BROKEN) log "ok: [$vm] before install: $before_state (vulnerable path reachable)" ;;
	*) die "reproducer before install on $vm: expected SAFE or BROKEN, got: $before_repro" ;;
	esac
	before_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
	assert_contains "$before_probe" "SPLICE_OK" "[$vm] before install: splice is allowed"

	log "[$vm] installing through OCI registry"
	install_out="$(vm_ssh "BPM_OCI_SCHEME=http NO_PROXY=10.0.2.2 no_proxy=10.0.2.2 shirudo-runtime bpm install oci://10.0.2.2:$REGISTRY_PORT/$PACKAGE_REPO:$PACKAGE_VERSION")"
	assert_contains "$install_out" "signed loader accepted" "[$vm] registry install: signed loader accepted"
	assert_contains "$install_out" "measured" "[$vm] registry install: load is measured"

	after_repro="$(run_nobody "$REPRO")"
	assert_contains "$after_repro" "BLOCKED" "[$vm] after install: reproducer is blocked"
	after_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
	assert_contains "$after_probe" "SPLICE_BLOCKED" "[$vm] after install: zero-copy splice is blocked"

	log "[$vm] uninstalling through OCI registry"
	uninstall_out="$(vm_ssh "BPM_OCI_SCHEME=http NO_PROXY=10.0.2.2 no_proxy=10.0.2.2 shirudo-runtime bpm uninstall $PACKAGE_NAME")"
	assert_contains "$uninstall_out" "measured" "[$vm] registry uninstall: unload is measured"
	assert_contains "$uninstall_out" "detached and unpinned" "[$vm] registry uninstall: upatch detached"

	after_unload_repro="$(run_nobody "$REPRO")"
	after_unload_state="$(printf '%s\n' "$after_unload_repro" | grep -E '^(SAFE|BROKEN)$' | tail -1 || true)"
	[[ "$after_unload_state" == "$before_state" ]] ||
		die "reproducer after uninstall on $vm: expected $before_state, got: $after_unload_repro"
	after_unload_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
	assert_contains "$after_unload_probe" "SPLICE_OK" "[$vm] after uninstall: splice is allowed again"

	log "[$vm] collecting and verifying TPM evidence"
	NONCE="$(openssl rand -hex 16)"
	vm_ssh "shirudo-runtime attest --nonce=$NONCE --output=/mnt/shirudo-out/registry-ev.json" >/dev/null
	attest_out="$(docker exec -e NONCE="$NONCE" -e PAYLOAD="$PAYLOAD" \
		-e PACKAGE_NAME="$PACKAGE_NAME" -e VM_NAME="$vm" -e PREFIX="$prefix" \
		"$CONTAINER" bash -lc '
		set -e
		cd /workspace/shirudo
		export PATH="$PWD:$PWD/tools/shirudo-build:$PATH"
		KEYS="/tmp/shirudo-test-vm-private-$(id -u)/operator-keys/keys"
		OWN="build/test-vm/host-bundle-bpf-next-verity/fixtures/own.der"
		EV="build/test-vm/vms/$VM_NAME/result/registry-ev.json"
		OUT_DIR="/results/$(dirname "$PREFIX")"
		mkdir -p "$OUT_DIR"
		shirudo attest predict --cert="$KEYS/cert.der" --cert="$OWN" \
			--event=load:$PACKAGE_NAME="$PAYLOAD" \
			--event=unload:$PACKAGE_NAME="$PAYLOAD" >/tmp/registry-predict.txt
		CHAIN=$(awk "/register_after_events:/ {print \$2}" /tmp/registry-predict.txt)
		shirudo attest verify --evidence="$EV" --nonce="$NONCE" \
			--ak-name="$(jq -r .ak.name "$EV")" --expect-chain="$CHAIN" >/tmp/registry-verify.txt
		cp "$EV" "/results/${PREFIX}-ev.json"
		cp /tmp/registry-predict.txt "/results/${PREFIX}-predict.txt"
		cp /tmp/registry-verify.txt "/results/${PREFIX}-verify.txt"
		cat /tmp/registry-verify.txt
	' 2>&1)"
	assert_contains "$attest_out" "verdict: ok" "[$vm] TPM verdict"
	docker exec "$CONTAINER" chmod 644 \
		"/results/${prefix}-ev.json" "/results/${prefix}-predict.txt" "/results/${prefix}-verify.txt"
	REGISTRY_LINES+=("vm: $vm result: before=$before_state -> installed=BLOCKED/SPLICE_BLOCKED -> uninstalled=$after_unload_state -> tpm=ok")
	log "[$vm] RESULT: before=$before_state | installed=BLOCKED/SPLICE_BLOCKED | uninstalled=$after_unload_state | tpm=ok"
	log "[$vm] registry proof PASS"
}

for vm in "${VM_NAMES[@]}"; do
	prove_registry_vm "$vm"
done

log_section "STEP 4/4: summary"
{
	printf 'Shirudo PoC registry E2E: PASS\n'
	printf 'date: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	printf 'vm_count: %s\n' "${#VM_NAMES[@]}"
	printf 'delivery: oci-direct-tag\n'
	printf 'registry: 10.0.2.2:%s (lab fixture, HTTP, no auth)\n' "$REGISTRY_PORT"
	printf 'package: %s:%s\n' "$PACKAGE_REPO" "$PACKAGE_VERSION"
	printf 'payload: %s\n' "$PAYLOAD"
	printf 'note: signed package and signed index were pushed; each target used direct OCI tag install, so signed-index subscription is not exercised\n'
	for line in "${REGISTRY_LINES[@]}"; do
		printf '%s\n' "$line"
	done
} | tee "$RESULTS_DIR/registry-summary.txt"

docker exec "$CONTAINER" chmod 644 /results/registry-package.bee /results/registry-payload.txt
log "registry E2E PASS; evidence is in results/registry/"
