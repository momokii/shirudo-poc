#!/usr/bin/env bash
# Signed-index delivery E2E: a signed config image points a target at a
# repository; the target verifies the signed index, installs by repository
# name, upgrades through the repository service, and refuses a tampered index.
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_docker
require_cmd openssl
ensure_checkout
ensure_container
container_running || die "container $CONTAINER is not running; run 'make up'"

VM_NAME="${INDEX_VM_NAME:-poc-index}"
PACKAGE_NAME="cve-2026-31431-alg-splice-block"
REPO_NAME="shirudo"
INDEX_REPO="shirudo/bpm-index"
PACKAGE_REPO="shirudo/$PACKAGE_NAME"
REPRO="/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-repro.py"
PROBE="/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-splice-probe.py"
KEYS="/tmp/shirudo-test-vm-private-0/operator-keys/keys"
CONFIG_PREFIX="/results/index-config"
PAYLOAD_10=""
PAYLOAD_11=""
INDEX_LINES=()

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

log_section "SIGNED-INDEX E2E: config image -> signed index -> install -> timer -> tamper"
log "what this test does:"
log "  1. build/push a signed package and its repository index"
log "  2. build a signed config image with a repository definition and certificate"
log "  3. activate the config on a disposable target"
log "  4. repo update -> install by repository name -> block the reproducer"
log "  5. push 1.1.0 and let the repository service upgrade the target"
log "  6. corrupt the index and prove the target refuses the update"
log "  7. uninstall, restore the before state, verify TPM evidence"
log "what success looks like:"
log "  config: Consistent=yes, Pending=no; source=shirudo"
log "  install: 1.0.0 -> BLOCKED; upgrade: 1.1.0; tampered index: refused"
log "  uninstall: before state restored; tpm=ok"
log "important limit:"
log "  HTTP fixture, lab config key, no TLS/auth; TLS/auth is a separate proof"
log "LAB TOPOLOGY:"
log "  operator: Docker container $CONTAINER (build/sign, registry fixture)"
log "  registry: local OCI fixture inside the same container (not a separate VM)"
log "  target VMs: 1 ($VM_NAME)"
log "  target agent: none; the target runs bpm repo update/install/upgrade"
log "  application: the reproducer inside the target, not a separate VM"

mkdir -p "$RESULTS_DIR/registry-index"
rm -f "$RESULTS_DIR/registry-index"/*.txt "$RESULTS_DIR/registry-index"/*.json 2>/dev/null || true
log "removing previous signed-index E2E VM state: $VM_NAME"
vm_clean

log "starting the lab-local OCI registry"
registry_start

log "booting target VM $VM_NAME"
vm_boot
log "VM $VM_NAME is ready"

log_section "STEP 1/7: build and push package 1.0.0"
docker exec -e PACKAGE_NAME="$PACKAGE_NAME" -e PACKAGE_REPO="$PACKAGE_REPO" \
	-e REGISTRY_PORT="$REGISTRY_PORT" -e KEYS="$KEYS" "$CONTAINER" bash -lc '
	set -e
	rm -rf /tmp/index-pkg /tmp/index-extract
	cp -a /workspace/shirudo/upatches/kernel-cve /tmp/index-pkg
	ln -s /workspace/shirudo/vendor /tmp/index-pkg/vendor
	ln -s /workspace/shirudo/bpf /tmp/index-pkg/bpf
	printf "# Signed-index E2E fixture package\n" >/tmp/index-pkg/README.md
	cd /tmp/index-pkg
	/workspace/shirudo/tools/shirudo-build/shirudo-build bpm build . \
		--version 1.0.0 --file "$PACKAGE_NAME.bee" --keys-dir "$KEYS" \
		--vmlinux /workspace/shirudo/vendor/linux/vmlinux.h
	cp "$PACKAGE_NAME-1.0.0.bee" /results/index-package-1.0.0.bee
	mkdir -p /tmp/index-extract
	tar xzf /results/index-package-1.0.0.bee -C /tmp/index-extract
	UPATCH="/tmp/index-extract/$PACKAGE_NAME-1.0.0/upatches/$PACKAGE_NAME.upatch"
	PAYLOAD=$(/workspace/shirudo/shirudo upatch info --json "$UPATCH" | jq -r .payload_sha256)
	printf "%s\n" "$PAYLOAD" >/results/registry-index/payload-1.0.0.txt
	export BPM_OCI_SCHEME=http NO_PROXY=127.0.0.1 no_proxy=127.0.0.1 REGISTRY_AUTH_FILE=/tmp/absent-auth.json
	unset BPM_OCI_CA_FILE BPM_OCI_USERNAME BPM_OCI_PASSWORD
	/workspace/shirudo/tools/shirudo-build/shirudo-build bpm push \
		/results/index-package-1.0.0.bee "oci://127.0.0.1:$REGISTRY_PORT/$PACKAGE_REPO" \
		--keys-dir "$KEYS" --new-index
'
PAYLOAD_10="$(docker exec "$CONTAINER" cat /results/registry-index/payload-1.0.0.txt)"
[[ "$PAYLOAD_10" =~ ^[0-9a-f]{64}$ ]] || die "could not read 1.0.0 payload digest"
for path in "$PACKAGE_REPO/manifests/1.0.0" "$INDEX_REPO/manifests/stable"; do
	code="$(docker exec "$CONTAINER" curl -sS -o /dev/null -w '%{http_code}' \
		"http://127.0.0.1:$REGISTRY_PORT/v2/$path" 2>/dev/null || true)"
	[[ "$code" == 200 ]] || die "registry does not serve $path (HTTP $code)"
done
log "registry serves package 1.0.0 and $INDEX_REPO:stable"

log_section "STEP 2/7: build and activate the signed config image"
docker exec -e PACKAGE_NAME="$PACKAGE_NAME" -e REPO_NAME="$REPO_NAME" \
	-e INDEX_REPO="$INDEX_REPO" -e REGISTRY_PORT="$REGISTRY_PORT" \
	-e KEYS="$KEYS" -e CONFIG_PREFIX="$CONFIG_PREFIX" \
	"$CONTAINER" bash -lc '
	set -e
	KEY=$(find /tmp -path "*/verity/private/config-c/signing_key.pem" -print -quit 2>/dev/null || true)
	[ -n "$KEY" ] || { echo "no fixture config-c signing key; boot a VM first" >&2; exit 1; }
	FIX=${KEY%/private/config-c/signing_key.pem}
	SRC="$FIX/source/config-a"
	[ -d "$SRC" ] || { echo "no config-a source at $SRC" >&2; exit 1; }
	ROOT=/tmp/index-config-root
	rm -rf "$ROOT"
	rm -f "$CONFIG_PREFIX".img "$CONFIG_PREFIX".verity "$CONFIG_PREFIX".roothash "$CONFIG_PREFIX".p7s
	mkdir -p "$ROOT"
	cp -a "$SRC/." "$ROOT/"
	mkdir -p "$ROOT/etc/shirudo/bpm/registries.d" "$ROOT/etc/shirudo/bpm/keys"
	cp "$KEYS/cert.der" "$ROOT/etc/shirudo/bpm/keys/$REPO_NAME.der"
	cat >"$ROOT/etc/shirudo/bpm/registries.d/$REPO_NAME.conf" <<CONF
endpoint = oci://10.0.2.2:$REGISTRY_PORT
index_repository = $INDEX_REPO
key_file = /etc/shirudo/bpm/keys/$REPO_NAME.der
CONF
	/workspace/shirudo/tools/gen-image/shirudo-gen-image \
		--source "$ROOT" --output "$CONFIG_PREFIX" --kind config \
		--keys-dir "$FIX/private/config-c" \
		--builder /workspace/shirudo/tools/shirudo-build/shirudo-build \
		>/results/registry-index/config-build.txt 2>&1
	PATH=/workspace/shirudo/tools/shirudo-build:$PATH \
		/workspace/shirudo/shirudo image verify "$CONFIG_PREFIX" \
		--cert "$FIX/private/config-c/cert.der" \
		>/results/registry-index/config-verify.txt 2>&1
	cat /results/registry-index/config-verify.txt
'
CONFIG_ROOT="$(docker exec "$CONTAINER" cat /results/registry-index/config-verify.txt | tail -1)"
[[ "$CONFIG_ROOT" =~ ^[0-9a-f]{64}$ ]] || die "could not read config root hash"
log "config image verified; root=$CONFIG_ROOT"

docker exec -e VM_NAME="$VM_NAME" -e CONFIG_PREFIX="$CONFIG_PREFIX" "$CONTAINER" bash -lc '
	set -e
	dir="/workspace/shirudo/build/test-vm/vms/$VM_NAME/result"
	mkdir -p "$dir"
	cp "$CONFIG_PREFIX".img "$CONFIG_PREFIX".verity "$CONFIG_PREFIX".roothash "$CONFIG_PREFIX".p7s "$dir/"
	chmod 644 "$dir"/index-config.*
'
config_update_out="$(vm_ssh 'shirudo-runtime image update /mnt/shirudo-out/index-config')"
printf '%s\n' "$config_update_out" >"$RESULTS_DIR/registry-index/config-update.txt"
image_status="$(vm_ssh 'shirudo-runtime image status')"
printf '%s\n' "$image_status" >"$RESULTS_DIR/registry-index/image-status.txt"
assert_contains "$image_status" "Pending:               no" "[$VM_NAME] config activation is not pending"
assert_contains "$image_status" "Consistent:            yes" "[$VM_NAME] config activation is consistent"
registers="$(vm_ssh 'shirudo-runtime bpm config register list')"
assert_contains "$registers" "shirudo" "[$VM_NAME] repository source is registered"

log_section "STEP 3/7: target baseline"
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

log_section "STEP 4/7: repo update and install by repository name"
repo_out="$(vm_ssh "BPM_OCI_SCHEME=http NO_PROXY=10.0.2.2 no_proxy=10.0.2.2 shirudo-runtime bpm repo update $REPO_NAME")"
printf '%s\n' "$repo_out" >"$RESULTS_DIR/registry-index/repo-update.txt"
[[ -z "$repo_out" ]] || log "repo update output: $repo_out"
log "ok: [$VM_NAME] bpm repo update $REPO_NAME"

install_out="$(vm_ssh "BPM_OCI_SCHEME=http NO_PROXY=10.0.2.2 no_proxy=10.0.2.2 shirudo-runtime bpm install $REPO_NAME/$PACKAGE_NAME")"
printf '%s\n' "$install_out" >"$RESULTS_DIR/registry-index/install-1.0.0.txt"
assert_contains "$install_out" "signed loader accepted" "[$VM_NAME] index install: signed loader accepted"
assert_contains "$install_out" "measured" "[$VM_NAME] index install: load is measured"
list_10="$(vm_ssh 'shirudo-runtime bpm list')"
assert_contains "$list_10" "1.0.0" "[$VM_NAME] bpm list shows 1.0.0"
assert_contains "$list_10" "$REPO_NAME" "[$VM_NAME] bpm list shows source $REPO_NAME"
after_repro="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $REPRO'")"
assert_contains "$after_repro" "BLOCKED" "[$VM_NAME] after install: reproducer is blocked"
after_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
assert_contains "$after_probe" "SPLICE_BLOCKED" "[$VM_NAME] after install: splice is blocked"
INDEX_LINES+=("install: 1.0.0 from $REPO_NAME -> BLOCKED")

log_section "STEP 5/7: push 1.1.0 and upgrade through the repository service"
docker exec -e PACKAGE_NAME="$PACKAGE_NAME" -e KEYS="$KEYS" -e PACKAGE_REPO="$PACKAGE_REPO" \
	-e REGISTRY_PORT="$REGISTRY_PORT" "$CONTAINER" bash -lc '
	set -e
	cd /tmp/index-pkg
	# Make 1.1.0 a real new payload, not a metadata-only rebuild. The extra
	# size guard is harmless for valid sends and changes the compiled loader.
	python3 - <<"PY"
from pathlib import Path
p = Path("sources/cve-2026-31431-crypto-algif-aead-copy-fail/mitigation/cve-2026-31431-alg-splice-block.bpf.c")
s = p.read_text()
needle = "\tif (BPF_CORE_READ(sock, sk, __sk_common.skc_family) != AF_ALG)\n\t\treturn 0;\n"
replacement = "\tif (size < 0)\n\t\treturn 0;\n\n" + needle
if needle not in s or replacement in s:
    raise SystemExit("could not add the 1.1.0 size guard")
p.write_text(s.replace(needle, replacement, 1))
PY
	/workspace/shirudo/tools/shirudo-build/shirudo-build bpm build . \
		--version 1.1.0 --file "$PACKAGE_NAME.bee" --keys-dir "$KEYS" \
		--vmlinux /workspace/shirudo/vendor/linux/vmlinux.h
	cp "$PACKAGE_NAME-1.1.0.bee" /results/index-package-1.1.0.bee
	mkdir -p /tmp/index-extract-11
	rm -rf /tmp/index-extract-11/*
	tar xzf /results/index-package-1.1.0.bee -C /tmp/index-extract-11
	UPATCH="/tmp/index-extract-11/$PACKAGE_NAME-1.1.0/upatches/$PACKAGE_NAME.upatch"
	PAYLOAD=$(/workspace/shirudo/shirudo upatch info --json "$UPATCH" | jq -r .payload_sha256)
	printf "%s\n" "$PAYLOAD" >/results/registry-index/payload-1.1.0.txt
	export BPM_OCI_SCHEME=http NO_PROXY=127.0.0.1 no_proxy=127.0.0.1 REGISTRY_AUTH_FILE=/tmp/absent-auth.json
	unset BPM_OCI_CA_FILE BPM_OCI_USERNAME BPM_OCI_PASSWORD
	/workspace/shirudo/tools/shirudo-build/shirudo-build bpm push \
		/results/index-package-1.1.0.bee "oci://127.0.0.1:$REGISTRY_PORT/$PACKAGE_REPO" \
		--keys-dir "$KEYS"
'
PAYLOAD_11="$(docker exec "$CONTAINER" cat /results/registry-index/payload-1.1.0.txt)"
[[ "$PAYLOAD_11" =~ ^[0-9a-f]{64}$ ]] || die "could not read 1.1.0 payload digest"
[[ "$PAYLOAD_11" != "$PAYLOAD_10" ]] ||
	die "1.1.0 payload did not change; the upgrade would be metadata-only"
log "1.1.0 payload changed: ${PAYLOAD_10:0:12}... -> ${PAYLOAD_11:0:12}..."

# The timer service reads transport/credentials from host state, not the signed
# config image. The HTTP fixture needs this file.
vm_ssh 'mkdir -p /etc/shirudo/bpm && printf "BPM_OCI_SCHEME=http\nNO_PROXY=10.0.2.2\nno_proxy=10.0.2.2\n" >/etc/shirudo/bpm/environment && chmod 644 /etc/shirudo/bpm/environment'
timer_state="$(vm_ssh 'systemctl is-active shirudo-bpm-repo-update.timer')"
assert_contains "$timer_state" "active" "[$VM_NAME] repository timer is active"
service_out="$(vm_ssh 'systemctl start shirudo-bpm-repo-update.service 2>&1; echo SERVICE_RC=$?; sleep 2; shirudo-runtime bpm list')"
printf '%s\n' "$service_out" >"$RESULTS_DIR/registry-index/service-upgrade.txt"
assert_contains "$service_out" "SERVICE_RC=0" "[$VM_NAME] repository service exited 0"
assert_contains "$service_out" "1.1.0" "[$VM_NAME] repository service upgraded to 1.1.0"
assert_contains "$service_out" "$REPO_NAME" "[$VM_NAME] upgraded package keeps source $REPO_NAME"
after_upgrade="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $REPRO'")"
assert_contains "$after_upgrade" "BLOCKED" "[$VM_NAME] after upgrade: reproducer is still blocked"
after_upgrade_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
assert_contains "$after_upgrade_probe" "SPLICE_BLOCKED" "[$VM_NAME] after upgrade: splice is still blocked"
INDEX_LINES+=("upgrade: 1.1.0 through $REPO_NAME service -> BLOCKED")

log_section "STEP 6/7: tampered index is refused"
docker exec -e ROOT="$REGISTRY_ROOT" "$CONTAINER" bash -lc '
	set -e
	manifest="$ROOT/shirudo/bpm-index/manifests/stable"
	blobs="$ROOT/shirudo/bpm-index/blobs"
	python3 - "$manifest" "$blobs" <<PY
import json
import sys
from pathlib import Path

manifest = json.loads(Path(sys.argv[1]).read_text())
blobs = Path(sys.argv[2])
for layer in manifest["layers"]:
    digest = layer["digest"]
    path = blobs / digest
    with path.open("r+b") as f:
        data = f.read()
        if not data:
            raise SystemExit(f"empty layer {digest}")
        f.seek(0)
        f.write(bytes([data[0] ^ 0xFF]))
    print(path)
PY
' >"$RESULTS_DIR/registry-index/tampered-index-blob.txt"
TAMPERED_INDEX_BLOB="$(tr '\n' ' ' <"$RESULTS_DIR/registry-index/tampered-index-blob.txt")"
log "tampered index blob: $TAMPERED_INDEX_BLOB"
if tampered_out="$(vm_ssh "BPM_OCI_SCHEME=http NO_PROXY=10.0.2.2 no_proxy=10.0.2.2 shirudo-runtime bpm repo update $REPO_NAME")"; then
	die "tampered-index repo update unexpectedly succeeded"
fi
printf '%s\n' "$tampered_out" >"$RESULTS_DIR/registry-index/tampered-index-update.txt"
[[ -n "$tampered_out" ]] || die "tampered-index repo update failed without an error message"
grep -Eiq 'error|key|digest|signature|invalid|reject|failed' <<<"$tampered_out" ||
	die "tampered-index repo update failed for the wrong reason: $tampered_out"
log "ok: [$VM_NAME] tampered index refused"
list_after_tamper="$(vm_ssh 'shirudo-runtime bpm list')"
assert_contains "$list_after_tamper" "1.1.0" "[$VM_NAME] tampered index did not change the installed version"
upatch_after_tamper="$(vm_ssh 'shirudo-runtime upatch list --json')"
assert_contains "$upatch_after_tamper" "$PACKAGE_NAME" "[$VM_NAME] tampered index did not unload the shield"
after_tamper="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $REPRO'")"
assert_contains "$after_tamper" "BLOCKED" "[$VM_NAME] after tampered index: reproducer is still blocked"
INDEX_LINES+=("tampered-index: repo update refused; 1.1.0 still loaded")

log_section "STEP 7/7: uninstall, restore, TPM evidence"
uninstall_out="$(vm_ssh "BPM_OCI_SCHEME=http NO_PROXY=10.0.2.2 no_proxy=10.0.2.2 shirudo-runtime bpm uninstall $PACKAGE_NAME")"
printf '%s\n' "$uninstall_out" >"$RESULTS_DIR/registry-index/uninstall.txt"
assert_contains "$uninstall_out" "measured" "[$VM_NAME] uninstall: unload is measured"
assert_contains "$uninstall_out" "detached and unpinned" "[$VM_NAME] uninstall: upatch detached"
after_unload_repro="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $REPRO'")"
after_unload_state="$(printf '%s\n' "$after_unload_repro" | grep -E '^(SAFE|BROKEN)$' | tail -1 || true)"
[[ "$after_unload_state" == "$before_state" ]] ||
	die "reproducer after uninstall on $VM_NAME: expected $before_state, got: $after_unload_repro"
after_unload_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
assert_contains "$after_unload_probe" "SPLICE_OK" "[$VM_NAME] after uninstall: splice is allowed again"

NONCE="$(openssl rand -hex 16)"
vm_ssh "shirudo-runtime attest --nonce=$NONCE --output=/mnt/shirudo-out/registry-index-ev.json" >/dev/null
attest_out="$(docker exec -e NONCE="$NONCE" -e PAYLOAD_10="$PAYLOAD_10" \
	-e PAYLOAD_11="$PAYLOAD_11" -e PACKAGE_NAME="$PACKAGE_NAME" -e VM_NAME="$VM_NAME" \
	-e CONFIG_ROOT="$CONFIG_ROOT" "$CONTAINER" bash -lc '
	set -e
	cd /workspace/shirudo
	export PATH="$PWD:$PWD/tools/shirudo-build:$PATH"
	KEYS="/tmp/shirudo-test-vm-private-$(id -u)/operator-keys/keys"
	OWN="build/test-vm/host-bundle-bpf-next-verity/fixtures/own.der"
	EV="build/test-vm/vms/$VM_NAME/result/registry-index-ev.json"
	OUT="/results/registry-index"
	mkdir -p "$OUT"
	shirudo attest predict --cert="$KEYS/cert.der" --cert="$OWN" \
		--event=load:$PACKAGE_NAME="$PAYLOAD_10" \
		--event=unload:$PACKAGE_NAME="$PAYLOAD_10" \
		--event=load:$PACKAGE_NAME="$PAYLOAD_11" \
		--event=unload:$PACKAGE_NAME="$PAYLOAD_11" >"$OUT/predict.txt"
	CHAIN=$(awk "/register_after_events:/ {print \$2}" "$OUT/predict.txt")
	shirudo attest verify --evidence="$EV" --nonce="$NONCE" \
		--ak-name="$(jq -r .ak.name "$EV")" --expect-chain="$CHAIN" \
		--expect-config-root="$CONFIG_ROOT" --expect-config-pcr=14 >"$OUT/verify.txt"
	cp "$EV" "$OUT/ev.json"
	cat "$OUT/verify.txt"
' 2>&1)"
assert_contains "$attest_out" "verdict: ok" "[$VM_NAME] TPM verdict"
docker exec "$CONTAINER" chmod 644 \
	/results/registry-index/ev.json /results/registry-index/predict.txt \
	/results/registry-index/verify.txt

{
	printf 'Shirudo PoC signed-index E2E: PASS\n'
	printf 'date: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	printf 'vm_count: 1\n'
	printf 'delivery: signed-config-image -> signed-index\n'
	printf 'registry: 10.0.2.2:%s (lab fixture, HTTP, no auth)\n' "$REGISTRY_PORT"
	printf 'source: %s\n' "$REPO_NAME"
	printf 'config_root: %s\n' "$CONFIG_ROOT"
	printf 'payload_1.0.0: %s\n' "$PAYLOAD_10"
	printf 'payload_1.1.0: %s\n' "$PAYLOAD_11"
	printf 'tampered_index_blob: %s\n' "$TAMPERED_INDEX_BLOB"
	for line in "${INDEX_LINES[@]}"; do
		printf '%s\n' "$line"
	done
	printf 'result: before=%s -> 1.0.0=BLOCKED -> 1.1.0=BLOCKED -> tampered-index=refused/still-blocked -> uninstalled=%s -> tpm=ok\n' \
		"$before_state" "$after_unload_state"
} | tee "$RESULTS_DIR/registry-index-summary.txt"

log "signed-index E2E PASS; evidence is in results/registry-index/"
