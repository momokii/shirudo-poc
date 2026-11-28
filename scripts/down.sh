#!/usr/bin/env bash
# Stop the lab container. The build volume and results are kept.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if container_exists; then
	if container_running; then
		docker stop "$CONTAINER" >/dev/null
		log "stopped container $CONTAINER"
	else
		log "container $CONTAINER is already stopped"
	fi
else
	log "container $CONTAINER does not exist"
fi
