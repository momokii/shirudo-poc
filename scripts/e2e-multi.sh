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
	count=$((10#$count))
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

log_section "MULTI-VM E2E: one signed upatch on independent targets"
log "LAB TOPOLOGY:"
log "  operator: Docker container $CONTAINER (build and sign; not a target VM)"
log "  registry: not used for THIS proof; delivery is the 9p share"
log "  target VMs: ${#VM_NAMES[@]} (${VM_NAMES[*]})"
log "  target agent: none; each target runs one-shot commands/timers"
log "  application: the reproducer inside each target, not a separate VM"
if [[ "${KEEP_VMS:-1}" == 0 ]]; then
	log "  VM count at end: 0 target VMs (this run will clean them)"
else
	log "  VM count at end: ${#VM_NAMES[@]} target VMs left running (use --no-keep to clean)"
fi
log "what this test does:"
log "  1. boot independent target VMs, each with its own kernel and vTPM"
log "  2. copy the same signed upatch to every target over the lab share"
log "  3. prove on each target: reachable -> blocked -> unloaded -> TPM evidence"
log "what success looks like:"
log "  every VM: before SAFE/BROKEN + SPLICE_OK -> BLOCKED/SPLICE_BLOCKED"
log "            -> unloaded same as before -> tpm=ok"
log "delivery: 9p share; use e2e-registry for the OCI delivery proof"

# A failed or refused run must not leave a stale PASS summary or old evidence.
docker exec "$CONTAINER" bash -lc 'rm -f /results/multi-summary.txt /results/multi/*'

# Reset this run's own fleet BEFORE the memory preflight. Otherwise VMs left
# by a previous e2e-multi run still consume RAM and make the next run refuse
# to start, even though this run would reset them a few lines later.
MULTI_LINES=()
CLEAN_VMS=("${VM_NAMES[@]}")
if [[ -z "${E2E_VM_NAMES:-}" ]]; then
	# A previous run with a larger VM_COUNT leaves extra poc-fleet-* names.
	# In default-name mode, sweep them too so they cannot hold RAM or fail
	# the next preflight. Explicit E2E_VM_NAMES only touches the named VMs.
	while IFS= read -r existing; do
		[[ -n "$existing" ]] && CLEAN_VMS+=("$existing")
	done < <(docker exec "$CONTAINER" bash -lc \
		'find /workspace/shirudo/build/test-vm/vms -maxdepth 1 -type d -name "poc-fleet-*" -printf "%f\n" 2>/dev/null' || true)
fi
seen=" "
for vm in "${CLEAN_VMS[@]}"; do
	[[ "$seen" == *" $vm "* ]] && continue
	seen+="$vm "
	VM_NAME="$vm"
	log "resetting fleet VM $VM_NAME"
	vm_clean
done

per_vm_gb="${MEM_PER_VM_GB:-4}"
reserve_gb="${MEM_RESERVE_GB:-2}"
[[ "$per_vm_gb" =~ ^[0-9]+$ ]] || die "MEM_PER_VM_GB must be an integer"
[[ "$reserve_gb" =~ ^[0-9]+$ ]] || die "MEM_RESERVE_GB must be an integer"
((per_vm_gb >= 1)) || die "MEM_PER_VM_GB must be at least 1"
mem_available_kb="$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)"
mem_available_gb=$((mem_available_kb / 1024 / 1024))
need_gb=$(( ${#VM_NAMES[@]} * per_vm_gb + reserve_gb ))
if ((mem_available_gb < need_gb)); then
	die "need about ${need_gb}G available for ${#VM_NAMES[@]} VMs (${per_vm_gb}G each + ${reserve_gb}G reserve), but only ${mem_available_gb}G is available; stop unused VMs or lower MEM_PER_VM_GB/MEM_RESERVE_GB only if you know the overhead"
fi
log "memory preflight: ${mem_available_gb}G available, ${need_gb}G required"

mkdir -p "$RESULTS_DIR/multi"
log "multi-VM targets: ${VM_NAMES[*]}"

for vm in "${VM_NAMES[@]}"; do
	VM_NAME="$vm"
	vm_boot
	log "VM $VM_NAME is ready"
done

build_upatch

for vm in "${VM_NAMES[@]}"; do
	copy_upatch_to_vm "$vm"
	proof_vm "$vm" "multi/$vm"
	MULTI_LINES+=("vm: $vm result: before=$PROOF_BEFORE_STATE -> loaded=$PROOF_AFTER_STATE (probe=$PROOF_AFTER_PROBE) -> unloaded=$PROOF_UNLOAD_STATE -> tpm=$PROOF_TPM")
done

printf '\n'
{
	printf 'Shirudo PoC multi-VM E2E: PASS\n'
	printf 'date: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	printf 'upstream: %s\n' "$(upstream_head)"
	printf 'vm_count: %s\n' "${#VM_NAMES[@]}"
	printf 'payload: %s\n' "$PAYLOAD"
	printf 'case: %s (%s, %s, %s)\n' "$CASE" "$CASE_CVE" "$CASE_KIND" "$CASE_STATUS"
	printf 'experiment: %s\n' "$CASE_EXPERIMENT"
	printf 'fix: %s\n' "$CASE_FIX"
	printf 'meaning: before=path reachable; loaded=attack denied; unloaded=path restored\n'
	for line in "${MULTI_LINES[@]}"; do
		printf '%s\n' "$line"
	done
} | tee "$RESULTS_DIR/multi-summary.txt"

if [[ "${KEEP_VMS:-1}" == "0" ]]; then
	log "KEEP_VMS=0: stopping the fleet VMs"
	for vm in "${VM_NAMES[@]}"; do
		VM_NAME="$vm"
		vm_clean
	done
fi

log_section "FINAL LAB STATE"
if [[ "${KEEP_VMS:-1}" == "0" ]]; then
	log "target VMs: 0 (cleaned)"
else
	log "target VMs: ${#VM_NAMES[@]} running (${VM_NAMES[*]})"
fi
log "operator: container $CONTAINER; registry: not used for this proof (9p delivery)"
log "OCI delivery is tested separately with: ./shirudo-lab e2e-registry"
log "multi-VM E2E PASS; evidence is in results/multi/"
