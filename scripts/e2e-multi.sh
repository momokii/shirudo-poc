#!/usr/bin/env bash
# Multi-VM end-to-end proof: boot several independent targets, copy the same
# signed upatch to each, run the behavioural checks and verify each target's
# own TPM evidence. This is a lab fleet, not a production registry rollout.
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$(dirname "${BASH_SOURCE[0]}")/proof.sh"

require_docker
require_cmd openssl
ensure_checkout
ensure_container
container_running || die "container $CONTAINER is not running; run 'make up'"

if [[ -n "${E2E_VM_NAMES:-}" ]]; then
	read -r -a VM_NAMES <<<"$E2E_VM_NAMES"
else
	count="${VM_COUNT:-2}"
	[[ "$count" =~ ^[0-9]+$ ]] || die "VM_COUNT must be an integer"
	((count >= 2)) || die "VM_COUNT must be at least 2 for a multi-VM proof"
	VM_NAMES=("poc-fleet-canary")
	for ((i = 1; i < count; i++)); do
		VM_NAMES+=("poc-fleet-prod-$i")
	done
fi

(( ${#VM_NAMES[@]} >= 2 )) || die "E2E_VM_NAMES must name at least two VMs"
seen=" "
for vm in "${VM_NAMES[@]}"; do
	[[ "$vm" =~ ^[A-Za-z0-9._-]+$ ]] || die "invalid VM name: $vm"
	[[ "$seen" != *" $vm "* ]] || die "duplicate VM name: $vm"
	seen+="$vm "
done

mkdir -p "$RESULTS_DIR/multi"
log "multi-VM targets: ${VM_NAMES[*]}"

for vm in "${VM_NAMES[@]}"; do
	VM_NAME="$vm"
	log "resetting fleet VM $VM_NAME"
	vm_clean
	vm_boot
	log "VM $VM_NAME is ready"
done

build_upatch

for vm in "${VM_NAMES[@]}"; do
	copy_upatch_to_vm "$vm"
	proof_vm "$vm" "multi/$vm"
done

{
	printf 'Shirudo PoC multi-VM E2E: PASS\n'
	printf 'date: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	printf 'upstream: %s\n' "$(upstream_head)"
	printf 'vm_count: %s\n' "${#VM_NAMES[@]}"
	printf 'payload: %s\n' "$PAYLOAD"
	for vm in "${VM_NAMES[@]}"; do
		printf 'vm: %s attestation=ok\n' "$vm"
	done
} | tee "$RESULTS_DIR/multi-summary.txt"

if [[ "${KEEP_VMS:-1}" == "0" ]]; then
	log "KEEP_VMS=0: stopping the fleet VMs"
	for vm in "${VM_NAMES[@]}"; do
		VM_NAME="$vm"
		vm_clean
	done
fi

log "multi-VM E2E PASS; evidence is in results/multi/"
