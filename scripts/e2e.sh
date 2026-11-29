#!/usr/bin/env bash
# Full end-to-end proof: fresh VM, signed upatch, unprivileged reproducer,
# TPM attestation. Exits non-zero if any assertion fails.
set -euo pipefail

# The E2E test always uses its own VM name so it never touches the
# interactive VM.
E2E_VM="${E2E_VM_NAME:-${SHIRUDO_E2E_VM_NAME:-poc-e2e}}"
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$(dirname "${BASH_SOURCE[0]}")/proof.sh"
VM_NAME="$E2E_VM"

require_docker
require_cmd openssl
ensure_checkout
ensure_container
container_running || die "container $CONTAINER is not running; run 'make up'"

# Remove a previous PASS summary before any new work, so a failed run can
# never leave an old success file looking current.
docker exec "$CONTAINER" bash -lc \
	'rm -f /results/e2e-summary.txt /results/e2e-ev.json /results/e2e-predict.txt /results/e2e-verify.txt /results/e2e-payload.txt'

log "resetting E2E VM $VM_NAME"
vm_clean
vm_boot
log "VM $VM_NAME is ready"

build_upatch
copy_upatch_to_vm "$VM_NAME"
proof_vm "$VM_NAME" "e2e"

{
	printf 'Shirudo PoC E2E: PASS\n'
	printf 'date: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	printf 'vm: %s\n' "$VM_NAME"
	printf 'experiment: CVE-2026-31431 AF_ALG zero-copy splice page-cache corruption\n'
	printf 'fix: signed BPF LSM %s (denies MSG_SPLICE_PAGES; copying AF_ALG remains)\n' "$UPATCH_NAME"
	printf 'result: before=%s -> loaded=%s -> unloaded=%s -> tpm=%s\n' \
		"$PROOF_BEFORE_STATE" "$PROOF_AFTER_STATE" "$PROOF_UNLOAD_STATE" "$PROOF_TPM"
	printf 'meaning: before=path reachable; loaded=attack denied; unloaded=path restored\n'
	printf 'upstream: %s\n' "$(upstream_head)"
	printf 'payload: %s\n' "$PAYLOAD"
	printf 'attestation: verdict %s\n' "$PROOF_TPM"
} | tee "$RESULTS_DIR/e2e-summary.txt"

log "E2E PASS; evidence is in results/"
