#!/usr/bin/env bash
# Start, stop, or report the lab-local OCI registry fixture.
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_docker

case "${1:-status}" in
start | up)
	ensure_container
	registry_start
	;;
stop | down)
	container_running || die "container $CONTAINER is not running"
	registry_stop
	log "local OCI registry stopped"
	;;
status)
	container_running || die "container $CONTAINER is not running"
	if registry_running; then
		printf 'registry: running\nport: %s\nroot: %s\nlog: %s\n' \
			"$REGISTRY_PORT" "$REGISTRY_ROOT" "$REGISTRY_LOG"
	else
		printf 'registry: stopped\nport: %s\n' "$REGISTRY_PORT"
		exit 1
	fi
	;;
*)
	die "usage: $0 {start|stop|status}"
	;;
esac
