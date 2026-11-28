#!/usr/bin/env bash
# Open an interactive shell in a running test VM.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_docker
container_running || die "container $CONTAINER is not running; run 'make up'"
vm_running || die "VM $VM_NAME is not running. Run 'make vm-list' to see running VMs, then 'make shell VM_NAME=<name>'."

exec docker exec -it "$CONTAINER" bash -lc \
	"cd /workspace/shirudo && make -C testing vm-ssh VM_NAME='$VM_NAME'"
