#!/usr/bin/env bash
# Full end-to-end proof: fresh VM, signed upatch, unprivileged reproducer,
# TPM attestation. Exits non-zero if any assertion fails.
set -euo pipefail

# The E2E test always uses its own VM name so it never touches the
# interactive VM.
E2E_VM="${E2E_VM_NAME:-${SHIRUDO_E2E_VM_NAME:-poc-e2e}}"
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
VM_NAME="$E2E_VM"

require_docker
require_cmd openssl
ensure_checkout
ensure_container
container_running || die "container $CONTAINER is not running; run 'make up'"

UPATCH_NAME="cve-2026-31431-alg-splice-block"
REPRO="/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-repro.py"
PROBE="/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-splice-probe.py"

log "resetting E2E VM $VM_NAME"
vm_clean
vm_boot
log "VM $VM_NAME is ready"

log "building and signing the CVE upatch"
docker exec -e VM_NAME="$VM_NAME" "$CONTAINER" bash -lc '
  cd /workspace/shirudo
  export PATH="$PWD:$PWD/tools/shirudo-build:$PATH"
  KEYS="/tmp/shirudo-test-vm-private-$(id -u)/operator-keys/keys"
  OUT="build/tutorial/cve-2026-31431-alg-splice-block.upatch"
  UNLOAD="build/tutorial/cve-2026-31431-alg-splice-block.unload.upatch"
  SRC="upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/mitigation/cve-2026-31431-alg-splice-block.bpf.c"
  mkdir -p build/tutorial
  rm -f "$OUT" "$UNLOAD"
  shirudo build "$SRC" --name cve-2026-31431-alg-splice-block \
    --keys-dir "$KEYS" --vmlinux vendor/linux/vmlinux.h \
    --extra-cflags "-I$PWD/vendor/libbpf" -o "$OUT"
  PAYLOAD=$(shirudo upatch info --json "$OUT" | jq -r .payload_sha256)
  shirudo build --unload cve-2026-31431-alg-splice-block \
    --payload-sha256 "$PAYLOAD" --keys-dir "$KEYS" -o "$UNLOAD"
  cp "$OUT" "$UNLOAD" "/workspace/shirudo/build/test-vm/vms/$VM_NAME/result/"
  printf "%s\n" "$PAYLOAD" >/results/e2e-payload.txt
'

# The guest uses an unprivileged account for the attack path. The test VM
# disables the kernel's AF_ALG unprivileged restriction for this demo.
sysctl_out="$(vm_ssh 'sysctl -w crypto.af_alg_restrict=0')"
assert_contains "$sysctl_out" "crypto.af_alg_restrict = 0" "unprivileged AF_ALG is enabled"

run_nobody() {
	vm_ssh "su -s /bin/sh nobody -c 'python3 $1'"
}

before_repro="$(run_nobody "$REPRO")"
before_state="$(printf '%s\n' "$before_repro" | grep -E '^(SAFE|BROKEN)$' | tail -1 || true)"
case "$before_state" in
SAFE | BROKEN) log "ok: reproducer reaches the path before load ($before_state)" ;;
*) die "reproducer before load: expected SAFE or BROKEN, got: $before_repro" ;;
esac

before_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
assert_contains "$before_probe" "SPLICE_OK" "splice is allowed before load"

load_out="$(vm_ssh "shirudo-runtime upatch load /mnt/shirudo-out/$UPATCH_NAME.upatch")"
assert_contains "$load_out" "signed loader accepted" "signed loader accepted"
assert_contains "$load_out" "measured" "load is measured into the TPM"

after_repro="$(run_nobody "$REPRO")"
assert_contains "$after_repro" "BLOCKED" "reproducer is blocked after load"

after_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
assert_contains "$after_probe" "SPLICE_BLOCKED" "zero-copy splice is blocked after load"

unload_out="$(vm_ssh "shirudo-runtime upatch unload /mnt/shirudo-out/$UPATCH_NAME.unload.upatch")"
assert_contains "$unload_out" "measured" "unload is measured into the TPM"

after_unload_repro="$(run_nobody "$REPRO")"
after_unload_state="$(printf '%s\n' "$after_unload_repro" | grep -E '^(SAFE|BROKEN)$' | tail -1 || true)"
[[ "$after_unload_state" == "$before_state" ]] ||
	die "reproducer after unload: expected $before_state, got: $after_unload_repro"
log "ok: reproducer returns to $before_state after unload"

after_unload_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
assert_contains "$after_unload_probe" "SPLICE_OK" "splice is allowed after unload"

log "collecting TPM evidence and verifying it offline"
NONCE="$(openssl rand -hex 16)"
vm_ssh "shirudo-runtime attest --nonce=$NONCE --output=/mnt/shirudo-out/e2e-ev.json" >/dev/null

attest_out="$(docker exec -e VM_NAME="$VM_NAME" -e NONCE="$NONCE" -e UPATCH_NAME="$UPATCH_NAME" "$CONTAINER" bash -lc '
  cd /workspace/shirudo
  export PATH="$PWD:$PWD/tools/shirudo-build:$PATH"
  KEYS="/tmp/shirudo-test-vm-private-$(id -u)/operator-keys/keys"
  OWN="build/test-vm/host-bundle-bpf-next-verity/fixtures/own.der"
  EV="build/test-vm/vms/$VM_NAME/result/e2e-ev.json"
  PAYLOAD=$(cat /results/e2e-payload.txt)
  shirudo attest predict --cert="$KEYS/cert.der" --cert="$OWN" \
    --event=load:$UPATCH_NAME="$PAYLOAD" \
    --event=unload:$UPATCH_NAME="$PAYLOAD" >/tmp/e2e-predict.txt
  CHAIN=$(awk "/register_after_events:/ {print \$2}" /tmp/e2e-predict.txt)
  shirudo attest verify --evidence="$EV" --nonce="$NONCE" \
    --ak-name="$(jq -r .ak.name "$EV")" --expect-chain="$CHAIN" >/tmp/e2e-verify.txt
  cp "$EV" /results/e2e-ev.json
  cp /tmp/e2e-predict.txt /results/e2e-predict.txt
  cp /tmp/e2e-verify.txt /results/e2e-verify.txt
  cat /tmp/e2e-verify.txt
' 2>&1)"
assert_contains "$attest_out" "verdict: ok" "TPM attestation verdict"
docker exec "$CONTAINER" chmod 644 /results/e2e-ev.json /results/e2e-predict.txt /results/e2e-verify.txt

{
	printf 'Shirudo PoC E2E: PASS\n'
	printf 'date: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	printf 'vm: %s\n' "$VM_NAME"
	printf 'upstream: %s\n' "$(upstream_head)"
	printf 'payload: %s\n' "$(docker exec "$CONTAINER" cat /results/e2e-payload.txt)"
	printf 'attestation: verdict ok\n'
} | tee "$RESULTS_DIR/e2e-summary.txt"

log "E2E PASS; evidence is in results/"
