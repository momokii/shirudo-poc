#!/usr/bin/env bash
# Recreate a test VM from scratch. Destroys the VM's disk and TPM state.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_docker
container_running || die "container $CONTAINER is not running; run 'make up'"

log "removing VM state for $VM_NAME"
vm_clean
log "booting fresh VM $VM_NAME"
vm_boot
log "VM $VM_NAME is ready"
