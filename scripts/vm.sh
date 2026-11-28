#!/usr/bin/env bash
# Boot a test VM, or report that it already exists.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_docker
container_running || die "container $CONTAINER is not running; run 'make up'"

if vm_state_exists; then
	if vm_running; then
		log "VM $VM_NAME is already running"
		exit 0
	fi
	die "VM $VM_NAME has state but is stopped. Run 'make vm-reset VM_NAME=$VM_NAME' or choose another name; see 'make vm-list'."
fi

log "booting VM $VM_NAME"
vm_boot
log "VM $VM_NAME is ready"
