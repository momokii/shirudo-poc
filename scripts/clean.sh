#!/usr/bin/env bash
# Destroy the lab container, build volume, image, and generated results.
# Requires CONFIRM=1. Pass --all to remove the upstream checkout too.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if [[ "${CONFIRM:-0}" != "1" ]]; then
	die "refusing to destroy the lab; run 'CONFIRM=1 make clean'"
fi

docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
docker volume rm "$BUILD_VOLUME" >/dev/null 2>&1 || true
docker image rm "$IMAGE" >/dev/null 2>&1 || true
rm -rf "$RESULTS_DIR"

if [[ "${1:-}" == "--all" ]]; then
	rm -rf "$SRC_DIR"
	log "removed upstream checkout"
fi

log "clean complete"
