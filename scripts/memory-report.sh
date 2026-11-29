#!/usr/bin/env bash
# Report the host memory policy and each VM's configured/resident/guest use.
# Read-only: it does not start, stop, or modify a VM.
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_docker
container_running || die "container $CONTAINER is not running; run 'make up'"

per_vm_gb="${MEM_PER_VM_GB:-4}"
reserve_gb="${MEM_RESERVE_GB:-2}"

printf 'host:\n'
awk '/^(MemTotal|MemAvailable|MemFree|CommitLimit|Committed_AS):/ {printf "  %s %s kB\n", $1, $2}' /proc/meminfo
printf '  overcommit_memory=%s\n' "$(cat /proc/sys/vm/overcommit_memory 2>/dev/null || echo unavailable)"
printf '  ksm_run=%s\n' "$(cat /sys/kernel/mm/ksm/run 2>/dev/null || echo unavailable)"
printf 'policy:\n'
printf '  per_vm_gb=%s reserve_gb=%s\n' "$per_vm_gb" "$reserve_gb"
printf '  two_vms=%sG three_vms=%sG\n' "$((2 * per_vm_gb + reserve_gb))" "$((3 * per_vm_gb + reserve_gb))"
printf 'vms:\n'

docker exec "$CONTAINER" bash -lc '
  found=0
  for dir in /workspace/shirudo/build/test-vm/vms/*/; do
    [ -d "$dir" ] || continue
    found=1
    name=${dir%/}
    name=${name##*/}
    state=stopped
    if pgrep -f "qemu-system.*vms/$name/" >/dev/null 2>&1; then
      state=running
    fi
    printf "  vm=%s state=%s\n" "$name" "$state"
    if [ -r "$dir/result/host-memory" ]; then
      grep -E "^(configured_memory|qemu_pid|qemu_vmsize_kb|qemu_vmrss_kb|qemu_pss_kb)=" "$dir/result/host-memory" | sed "s/^/    /"
    fi
    if [ -r "$dir/result/boot-memory" ]; then
      grep -E "^(guest_mem_total_kb|guest_mem_available_kb|guest_mem_used_kb|guest_mem_used_percent)=" "$dir/result/boot-memory" | sed "s/^/    /"
    fi
  done
  [ "$found" -eq 1 ] || echo "  none"
'
