#!/usr/bin/env bash
# List test VMs and whether their QEMU process is running.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_docker
container_running || die "container $CONTAINER is not running; run 'make up'"

docker exec "$CONTAINER" bash -lc '
  found=0
  for dir in /workspace/shirudo/build/test-vm/vms/*/; do
    [ -d "$dir" ] || continue
    found=1
    name=${dir%/}
    name=${name##*/}
    if pgrep -f "qemu-system.*vms/$name/" >/dev/null 2>&1; then
      state=running
    else
      state=stopped
    fi
    printf "%-24s %s\n" "$name" "$state"
  done
  [ "$found" -eq 1 ] || echo "no VMs"
'
