#!/usr/bin/env bash
# Build the lab Docker image, unless it already exists.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_docker
ensure_checkout

if docker image inspect "$IMAGE" >/dev/null 2>&1 && [[ "${FORCE:-0}" != "1" ]]; then
	log "image $IMAGE already exists; use FORCE=1 to rebuild"
	exit 0
fi

log "building $IMAGE from docker/Dockerfile"
docker build -t "$IMAGE" -f "$ROOT/docker/Dockerfile" "$ROOT"
log "image built: $IMAGE"
