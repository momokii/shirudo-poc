#!/usr/bin/env bash
# Registry negative E2E: prove the signed-load path fails closed.
#
# Positive registry E2E proves a trusted package loads. This test proves that
# an untrusted signer, a tampered package, and a wrong unload are refused, that
# no refused artifact is loaded, and that a good package still works afterward.
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_docker
require_cmd openssl
ensure_checkout
ensure_container
container_running || die "container $CONTAINER is not running; run 'make up'"

VM_NAME="${NEGATIVE_VM_NAME:-poc-negative}"
PACKAGE_NAME="cve-2026-31431-alg-splice-block"
PACKAGE_VERSION="1.0.0"
REPRO="/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-repro.py"
PROBE="/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-splice-probe.py"
# docker exec runs as root in the lab container
KEYS="/tmp/shirudo-test-vm-private-0/operator-keys/keys"
ROGUE_KEYS="/tmp/shirudo-negative-rogue-keys"
PAYLOAD=""
NEGATIVE_LINES=()

cleanup() {
	local rc=$?
	if [[ "${KEEP_REGISTRY:-0}" != 1 ]]; then
		registry_stop
	fi
	if [[ "${KEEP_VM:-0}" != 1 ]]; then
		vm_clean
	fi
	log_section "FINAL LAB STATE"
	if [[ "${KEEP_VM:-0}" == 1 ]]; then
		log "target VMs: 1 kept ($VM_NAME)"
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

log_section "REGISTRY NEGATIVE E2E: fail-closed admission"
log "what this test does:"
log "  1. build a trusted package, a rogue-signer package, and a tampered package"
log "  2. push all three to the local OCI fixture"
log "  3. prove rogue signer and tampered package are refused and never loaded"
log "  4. install the good package, prove a wrong unload is refused while the shield stays on"
log "  5. uninstall correctly, restore the before state, and verify TPM evidence"
log "what success looks like:"
log "  rogue install: refused, upatch list empty"
log "  tampered install: refused, upatch list empty"
log "  good install: BLOCKED/SPLICE_BLOCKED; wrong unload: refused, still BLOCKED"
log "  correct uninstall: before state restored; tpm=ok"
log "important limit:"
log "  this is direct OCI tag install; signed-index subscription is not exercised"
log "LAB TOPOLOGY:"
log "  operator: Docker container $CONTAINER (build and sign; not a target VM)"
log "  registry: local OCI fixture inside the same container (not a separate VM)"
log "  target VMs: 1 ($VM_NAME)"
log "  target agent: none; the target runs bpm install/uninstall"
log "  application: the reproducer inside the target, not a separate VM"
if [[ "${KEEP_VM:-0}" == 1 ]]; then
	log "  VM count at end: 1 target VM kept; registry kept only with --keep-registry"
else
	log "  VM count at end: 0 target VMs (cleaned); registry is stopped"
fi

mkdir -p "$RESULTS_DIR/registry-negative"
rm -f "$RESULTS_DIR/registry-negative"/*.txt "$RESULTS_DIR/registry-negative"/*.json 2>/dev/null || true
log "removing previous negative E2E VM state: $VM_NAME"
vm_clean

log "starting the lab-local OCI registry"
registry_start

log "booting target VM $VM_NAME"
vm_boot
log "VM $VM_NAME is ready"

log_section "STEP 1/5: build trusted, rogue, and tampered artifacts"
docker exec -e PACKAGE_NAME="$PACKAGE_NAME" -e PACKAGE_VERSION="$PACKAGE_VERSION" \
	-e KEYS="$KEYS" -e ROGUE_KEYS="$ROGUE_KEYS" "$CONTAINER" bash -lc '
	set -e
	rm -rf /tmp/registry-negative-pkg /tmp/registry-negative-extract "$ROGUE_KEYS"
	cp -a /workspace/shirudo/upatches/kernel-cve /tmp/registry-negative-pkg
	ln -s /workspace/shirudo/vendor /tmp/registry-negative-pkg/vendor
	ln -s /workspace/shirudo/bpf /tmp/registry-negative-pkg/bpf
	printf "# Registry negative E2E fixture package\n" >/tmp/registry-negative-pkg/README.md
	cd /tmp/registry-negative-pkg
	/workspace/shirudo/tools/shirudo-build/shirudo-build bpm build . \
		--version "$PACKAGE_VERSION" \
		--file "$PACKAGE_NAME.bee" \
		--keys-dir "$KEYS" \
		--vmlinux /workspace/shirudo/vendor/linux/vmlinux.h
	cp "$PACKAGE_NAME-$PACKAGE_VERSION.bee" /results/negative-good.bee
	/workspace/shirudo/shirudo genkey --keys-dir "$ROGUE_KEYS"
	/workspace/shirudo/tools/shirudo-build/shirudo-build bpm build . \
		--version "$PACKAGE_VERSION" \
		--file "$PACKAGE_NAME.bee" \
		--keys-dir "$ROGUE_KEYS" \
		--vmlinux /workspace/shirudo/vendor/linux/vmlinux.h
	cp "$PACKAGE_NAME-$PACKAGE_VERSION.bee" /results/negative-rogue.bee
	mkdir -p /tmp/registry-negative-extract
	tar xzf /results/negative-good.bee -C /tmp/registry-negative-extract
	UPATCH="/tmp/registry-negative-extract/$PACKAGE_NAME-$PACKAGE_VERSION/upatches/$PACKAGE_NAME.upatch"
	PAYLOAD=$(/workspace/shirudo/shirudo upatch info --json "$UPATCH" | jq -r .payload_sha256)
	printf "%s\n" "$PAYLOAD" >/results/registry-negative/payload.txt
	# A validly signed unload for a different payload. The target must reject
	# it and keep the currently loaded package.
	/workspace/shirudo/tools/shirudo-build/shirudo-build \
		--unload "$PACKAGE_NAME" \
		--payload-sha256 0000000000000000000000000000000000000000000000000000000000000000 \
		--keys-dir "$KEYS" \
		--output /results/negative-wrong-unload.upatch
	chmod 644 /results/negative-good.bee /results/negative-rogue.bee /results/negative-wrong-unload.upatch
'
PAYLOAD="$(docker exec "$CONTAINER" cat /results/registry-negative/payload.txt)"
[[ "$PAYLOAD" =~ ^[0-9a-f]{64}$ ]] || die "could not read package payload digest"

log_section "STEP 2/5: push trusted, tampered, and rogue packages"
docker exec -e PACKAGE_NAME="$PACKAGE_NAME" -e REGISTRY_PORT="$REGISTRY_PORT" \
	-e KEYS="$KEYS" -e ROGUE_KEYS="$ROGUE_KEYS" "$CONTAINER" bash -lc '
	set -e
	export BPM_OCI_SCHEME=http NO_PROXY=127.0.0.1 no_proxy=127.0.0.1
	export REGISTRY_AUTH_FILE=/tmp/absent-auth.json
	unset BPM_OCI_CA_FILE BPM_OCI_USERNAME BPM_OCI_PASSWORD
	/workspace/shirudo/tools/shirudo-build/shirudo-build bpm push \
		/results/negative-good.bee "oci://127.0.0.1:$REGISTRY_PORT/shirudo/good" \
		--keys-dir "$KEYS" --new-index
	/workspace/shirudo/tools/shirudo-build/shirudo-build bpm push \
		/results/negative-good.bee "oci://127.0.0.1:$REGISTRY_PORT/shirudo/tampered" \
		--keys-dir "$KEYS"
	/workspace/shirudo/tools/shirudo-build/shirudo-build bpm push \
		/results/negative-rogue.bee "oci://127.0.0.1:$REGISTRY_PORT/shirudo-rogue/rogue" \
		--keys-dir "$ROGUE_KEYS" --new-index
'

# Corrupt one package layer after the index and manifest were signed. The
# target must detect the digest mismatch before loading anything.
docker exec -e ROOT="$REGISTRY_ROOT" "$CONTAINER" bash -lc '
	set -e
	blob=$(find "$ROOT/shirudo/tampered/blobs" -type f -printf "%s %p\n" | sort -nr | head -1 | cut -d" " -f2-)
	[ -n "$blob" ] || { echo "no package blob found" >&2; exit 1; }
	python3 - "$blob" <<"PY"
import sys
p = sys.argv[1]
with open(p, "r+b") as f:
    data = f.read()
    if not data:
        raise SystemExit("empty blob")
    f.seek(0)
    f.write(bytes([data[0] ^ 0xFF]))
print(p)
PY
' >"$RESULTS_DIR/registry-negative/tampered-blob.txt"
TAMPERED_BLOB="$(cat "$RESULTS_DIR/registry-negative/tampered-blob.txt")"
log "tampered package blob: $TAMPERED_BLOB"

for path in "shirudo/good/manifests/$PACKAGE_VERSION" "shirudo/tampered/manifests/$PACKAGE_VERSION" \
	"shirudo-rogue/rogue/manifests/$PACKAGE_VERSION"; do
	code="$(docker exec "$CONTAINER" curl -sS -o /dev/null -w '%{http_code}' \
		"http://127.0.0.1:$REGISTRY_PORT/v2/$path" 2>/dev/null || true)"
	[[ "$code" == 200 ]] || die "registry does not serve $path (HTTP $code)"
done
log "registry serves trusted, tampered, and rogue package manifests"

log_section "STEP 3/5: target baseline and negative installs"
sysctl_out="$(vm_ssh 'sysctl -w crypto.af_alg_restrict=0')"
assert_contains "$sysctl_out" "crypto.af_alg_restrict = 0" "[$VM_NAME] unprivileged AF_ALG is enabled"
before_repro="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $REPRO'")"
before_state="$(printf '%s\n' "$before_repro" | grep -E '^(SAFE|BROKEN)$' | tail -1 || true)"
case "$before_state" in
SAFE | BROKEN) log "ok: [$VM_NAME] before install: $before_state (vulnerable path reachable)" ;;
*) die "reproducer before install on $VM_NAME: expected SAFE or BROKEN, got: $before_repro" ;;
esac
before_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
assert_contains "$before_probe" "SPLICE_OK" "[$VM_NAME] before install: splice is allowed"

assert_no_loaded() {
	local list
	list="$(vm_ssh 'shirudo-runtime upatch list --json')"
	assert_contains "$list" '"upatches":[]' "[$VM_NAME] no upatch is loaded"
}

log_section "NEGATIVE 1/3: untrusted signer is refused"
if rogue_out="$(vm_ssh "BPM_OCI_SCHEME=http NO_PROXY=10.0.2.2 no_proxy=10.0.2.2 shirudo-runtime bpm install oci://10.0.2.2:$REGISTRY_PORT/shirudo-rogue/rogue:$PACKAGE_VERSION")"; then
	die "untrusted-signer install unexpectedly succeeded"
fi
printf '%s\n' "$rogue_out" >"$RESULTS_DIR/registry-negative/rogue-install.txt"
[[ -n "$rogue_out" ]] || die "untrusted-signer install failed without an error message"
log "ok: [$VM_NAME] untrusted-signer install was refused"
assert_no_loaded
NEGATIVE_LINES+=("untrusted-signer: refused, no upatch loaded")

log_section "NEGATIVE 2/3: tampered package is refused"
if tampered_out="$(vm_ssh "BPM_OCI_SCHEME=http NO_PROXY=10.0.2.2 no_proxy=10.0.2.2 shirudo-runtime bpm install oci://10.0.2.2:$REGISTRY_PORT/shirudo/tampered:$PACKAGE_VERSION")"; then
	die "tampered-package install unexpectedly succeeded"
fi
printf '%s\n' "$tampered_out" >"$RESULTS_DIR/registry-negative/tampered-install.txt"
[[ -n "$tampered_out" ]] || die "tampered-package install failed without an error message"
log "ok: [$VM_NAME] tampered-package install was refused"
assert_no_loaded
NEGATIVE_LINES+=("tampered-package: refused, no upatch loaded")

log_section "STEP 4/5: good install, wrong unload, recovery"
log "[$VM_NAME] installing the trusted package"
install_out="$(vm_ssh "BPM_OCI_SCHEME=http NO_PROXY=10.0.2.2 no_proxy=10.0.2.2 shirudo-runtime bpm install oci://10.0.2.2:$REGISTRY_PORT/shirudo/good:$PACKAGE_VERSION")"
assert_contains "$install_out" "signed loader accepted" "[$VM_NAME] good install: signed loader accepted"
assert_contains "$install_out" "measured" "[$VM_NAME] good install: load is measured"
after_repro="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $REPRO'")"
assert_contains "$after_repro" "BLOCKED" "[$VM_NAME] after good install: reproducer is blocked"
after_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
assert_contains "$after_probe" "SPLICE_BLOCKED" "[$VM_NAME] after good install: splice is blocked"

log_section "NEGATIVE 3/3: wrong unload payload is refused"
# /mnt/shirudo-out is the VM's result share, not the host /results mount.
docker exec -e VM_NAME="$VM_NAME" "$CONTAINER" bash -lc '
	dir="/workspace/shirudo/build/test-vm/vms/$VM_NAME/result"
	mkdir -p "$dir"
	cp /results/negative-wrong-unload.upatch "$dir/"
	chmod 644 "$dir/negative-wrong-unload.upatch"
'
if wrong_out="$(vm_ssh 'shirudo-runtime upatch unload /mnt/shirudo-out/negative-wrong-unload.upatch')"; then
	die "wrong-payload unload unexpectedly succeeded"
fi
printf '%s\n' "$wrong_out" >"$RESULTS_DIR/registry-negative/wrong-unload.txt"
[[ -n "$wrong_out" ]] || die "wrong-payload unload failed without an error message"
grep -Eiq 'payload|digest|mismatch|does not match' <<<"$wrong_out" ||
	die "wrong-payload unload was refused for the wrong reason: $wrong_out"
log "ok: [$VM_NAME] wrong-payload unload was refused (payload mismatch)"
still_repro="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $REPRO'")"
assert_contains "$still_repro" "BLOCKED" "[$VM_NAME] after refused unload: shield is still active"
still_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
assert_contains "$still_probe" "SPLICE_BLOCKED" "[$VM_NAME] after refused unload: splice is still blocked"
NEGATIVE_LINES+=("wrong-unload: refused, shield still active")

log "[$VM_NAME] correctly uninstalling the trusted package"
uninstall_out="$(vm_ssh "BPM_OCI_SCHEME=http NO_PROXY=10.0.2.2 no_proxy=10.0.2.2 shirudo-runtime bpm uninstall $PACKAGE_NAME")"
assert_contains "$uninstall_out" "measured" "[$VM_NAME] uninstall: unload is measured"
assert_contains "$uninstall_out" "detached and unpinned" "[$VM_NAME] uninstall: upatch detached"
after_unload_repro="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $REPRO'")"
after_unload_state="$(printf '%s\n' "$after_unload_repro" | grep -E '^(SAFE|BROKEN)$' | tail -1 || true)"
[[ "$after_unload_state" == "$before_state" ]] ||
	die "reproducer after uninstall on $VM_NAME: expected $before_state, got: $after_unload_repro"
after_unload_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
assert_contains "$after_unload_probe" "SPLICE_OK" "[$VM_NAME] after uninstall: splice is allowed again"

log_section "STEP 5/5: TPM evidence and summary"
NONCE="$(openssl rand -hex 16)"
vm_ssh "shirudo-runtime attest --nonce=$NONCE --output=/mnt/shirudo-out/registry-negative-ev.json" >/dev/null
attest_out="$(docker exec -e NONCE="$NONCE" -e PAYLOAD="$PAYLOAD" \
	-e PACKAGE_NAME="$PACKAGE_NAME" -e VM_NAME="$VM_NAME" "$CONTAINER" bash -lc '
	set -e
	cd /workspace/shirudo
	export PATH="$PWD:$PWD/tools/shirudo-build:$PATH"
	KEYS="/tmp/shirudo-test-vm-private-$(id -u)/operator-keys/keys"
	OWN="build/test-vm/host-bundle-bpf-next-verity/fixtures/own.der"
	EV="build/test-vm/vms/$VM_NAME/result/registry-negative-ev.json"
	OUT_DIR="/results/registry-negative"
	mkdir -p "$OUT_DIR"
	shirudo attest predict --cert="$KEYS/cert.der" --cert="$OWN" \
		--event=load:$PACKAGE_NAME="$PAYLOAD" \
		--event=unload:$PACKAGE_NAME="$PAYLOAD" >/tmp/registry-negative-predict.txt
	CHAIN=$(awk "/register_after_events:/ {print \$2}" /tmp/registry-negative-predict.txt)
	shirudo attest verify --evidence="$EV" --nonce="$NONCE" \
		--ak-name="$(jq -r .ak.name "$EV")" --expect-chain="$CHAIN" >/tmp/registry-negative-verify.txt
	cp "$EV" "$OUT_DIR/ev.json"
	cp /tmp/registry-negative-predict.txt "$OUT_DIR/predict.txt"
	cp /tmp/registry-negative-verify.txt "$OUT_DIR/verify.txt"
	cat /tmp/registry-negative-verify.txt
' 2>&1)"
assert_contains "$attest_out" "verdict: ok" "[$VM_NAME] TPM verdict"
docker exec "$CONTAINER" chmod 644 \
	"/results/registry-negative/ev.json" "/results/registry-negative/predict.txt" \
	"/results/registry-negative/verify.txt"

{
	printf 'Shirudo PoC registry negative E2E: PASS\n'
	printf 'date: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	printf 'vm_count: 1\n'
	printf 'delivery: oci-direct-tag\n'
	printf 'registry: 10.0.2.2:%s (lab fixture, HTTP, no auth)\n' "$REGISTRY_PORT"
	printf 'package: %s:%s\n' "$PACKAGE_NAME" "$PACKAGE_VERSION"
	printf 'payload: %s\n' "$PAYLOAD"
	printf 'tampered_blob: %s\n' "$TAMPERED_BLOB"
	printf 'note: negative installs must leave no loaded upatch; only the good load/unload is measured\n'
	for line in "${NEGATIVE_LINES[@]}"; do
		printf '%s\n' "$line"
	done
	printf 'vm: %s result: before=%s -> good_install=BLOCKED/SPLICE_BLOCKED -> wrong_unload=refused/still_blocked -> uninstalled=%s -> tpm=ok\n' \
		"$VM_NAME" "$before_state" "$after_unload_state"
} | tee "$RESULTS_DIR/registry-negative-summary.txt"

log "registry negative E2E PASS; evidence is in results/registry-negative/"
