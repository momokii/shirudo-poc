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

log_section "CORE E2E: signed shield blocks one CVE path"
log "what this test does:"
log "  1. boot one target VM and run the reproducer as nobody"
log "  2. load a signed upatch and run the same attempt again"
log "  3. prove the attack is blocked while the shield is loaded"
log "  4. unload, restore the before state, and verify TPM evidence"
log "what success looks like:"
log "  before=SAFE or BROKEN -> loaded=BLOCKED -> unloaded=same as before -> tpm=ok"
log "what it does not prove:"
log "  production boot/fleet, other attack variants, or shield correctness"
log "docs: docs/start-here.md and docs/reading-the-e2e-log.md"

log_section "LAB TOPOLOGY"
log "operator: Docker container $CONTAINER (build and sign; not a target VM)"
log "registry: not used; the artifact is copied over the 9p share"
log "target VMs: 1 ($VM_NAME)"
log "target agent: none; the target runs one-shot commands"
log "application: the reproducer inside the target, not a separate VM"
log "VM count at end: 1 target VM ($VM_NAME) left running by design"

log "resetting E2E VM $VM_NAME"
vm_clean
vm_boot
log "VM $VM_NAME is ready"

build_upatch
if [[ "${CUSTOM_CASE:-0}" == 1 ]]; then
	: "${CUSTOM_ID:?custom run requires CUSTOM_ID}"
	docker exec -e VM_NAME="$VM_NAME" -e CUSTOM_ID="$CUSTOM_ID" "$CONTAINER" bash -lc '
		set -e
		dir="/workspace/shirudo/build/test-vm/vms/$VM_NAME/result"
		mkdir -p "$dir"
		cp "/results/custom/$CUSTOM_ID/repro.py" "$dir/custom-repro.py"
		cp "/results/custom/$CUSTOM_ID/probe.py" "$dir/custom-probe.py"
	'
fi
copy_upatch_to_vm "$VM_NAME"
proof_vm "$VM_NAME" "e2e"

printf '\n'
{
	printf 'Shirudo PoC E2E: PASS\n'
	printf 'date: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	printf 'vm: %s\n' "$VM_NAME"
	printf 'case: %s (%s, %s, %s)\n' "$CASE" "$CASE_CVE" "$CASE_KIND" "$CASE_STATUS"
	printf 'experiment: %s\n' "$CASE_EXPERIMENT"
	printf 'fix: %s\n' "$CASE_FIX"
	printf 'result: before=%s -> loaded=%s (probe=%s) -> unloaded=%s -> tpm=%s\n' \
		"$PROOF_BEFORE_STATE" "$PROOF_AFTER_STATE" "$PROOF_AFTER_PROBE" "$PROOF_UNLOAD_STATE" "$PROOF_TPM"
	printf 'meaning: before=path reachable; loaded=attack denied; unloaded=path restored\n'
	printf 'upstream: %s\n' "$(upstream_head)"
	printf 'payload: %s\n' "$PAYLOAD"
	printf 'attestation: verdict %s\n' "$PROOF_TPM"
} | tee "$RESULTS_DIR/e2e-summary.txt"

log_section "FINAL LAB STATE"
log "target VMs: 1 running ($VM_NAME)"
log "operator: container $CONTAINER; registry: not used"
log "E2E PASS; evidence is in results/"
