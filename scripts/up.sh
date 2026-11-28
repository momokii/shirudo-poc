#!/usr/bin/env bash
# Start or reuse the lab container.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_docker
ensure_container
container_running || die "container $CONTAINER did not start"

# Warn if the running container uses an older image than the one on disk.
container_image="$(docker inspect -f '{{.Image}}' "$CONTAINER" 2>/dev/null || true)"
image_id="$(docker image inspect -f '{{.Id}}' "$IMAGE" 2>/dev/null || true)"
if [[ -n "$container_image" && -n "$image_id" && "$container_image" != "$image_id" ]]; then
	log "warning: container $CONTAINER uses an older image; run 'make down && make up' to refresh"
fi

log "container $CONTAINER is running"
docker exec "$CONTAINER" bash -lc '
  set -e
  test -w /dev/kvm
  printf "KVM: ok\n"
  printf "memlock: %s\n" "$(ulimit -l)"
  printf "kernel modules dir: %s\n" "$(test -d /lib/modules && echo present || echo missing)"
'
