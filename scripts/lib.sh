#!/usr/bin/env bash
# Shared helpers for the Shirudo PoC lab.
# shellcheck shell=bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

IMAGE="${SHIRUDO_POC_IMAGE:-${IMAGE:-shirudo-poc:2604}}"
CONTAINER="${SHIRUDO_POC_CONTAINER:-${CONTAINER:-shirudo-poc}}"
BUILD_VOLUME="${SHIRUDO_POC_BUILD_VOLUME:-shirudo-poc-build-2604}"
VM_NAME="${SHIRUDO_VM_NAME:-${VM_NAME:-poc}}"
SHIRUDO_REF="${SHIRUDO_REF:-4973f9b941016c0088b98183a5384d54ab7ba37c}"
RESULTS_DIR="$ROOT/results"
SRC_DIR="$ROOT/src/shirudo"

log() { printf '[poc] %s\n' "$*" >&2; }
log_blank() { printf '\n' >&2; }
log_section() {
	log_blank
	log "============================================================"
	log "$*"
	log "============================================================"
	log_blank
}
die() { printf '[poc] error: %s\n' "$*" >&2; exit 1; }

require_cmd() {
	command -v "$1" >/dev/null 2>&1 || die "missing command: $1"
}

require_docker() {
	require_cmd docker
	docker info >/dev/null 2>&1 || die "Docker is not running or not accessible"
	[[ -w /dev/kvm ]] || die "/dev/kvm is not writable; KVM is required"
}

container_exists() {
	docker container inspect "$CONTAINER" >/dev/null 2>&1
}

container_running() {
	[[ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER" 2>/dev/null || true)" == "true" ]]
}

ensure_checkout() {
	if [[ ! -d "$SRC_DIR/.git" ]]; then
		require_cmd git
		mkdir -p "$(dirname "$SRC_DIR")"
		log "cloning shirudo-dev/shirudo into src/shirudo"
		git clone --depth 1 https://github.com/shirudo-dev/shirudo.git "$SRC_DIR"
	fi

	local head
	head="$(git -C "$SRC_DIR" rev-parse HEAD 2>/dev/null || true)"
	if [[ "$head" != "$SHIRUDO_REF" ]]; then
		log "checking out pinned upstream commit ${SHIRUDO_REF:0:7}"
		git -C "$SRC_DIR" fetch --depth 1 origin "$SHIRUDO_REF" \
			|| die "could not fetch pinned upstream commit $SHIRUDO_REF"
		git -C "$SRC_DIR" checkout --detach FETCH_HEAD \
			|| die "could not check out pinned upstream commit $SHIRUDO_REF"
		head="$(git -C "$SRC_DIR" rev-parse HEAD)"
	fi

	[[ "$head" == "$SHIRUDO_REF" ]] ||
		die "upstream checkout is $head, expected $SHIRUDO_REF"
}

ensure_container() {
	mkdir -p "$RESULTS_DIR"
	if container_exists; then
		if ! container_running; then
			log "starting existing container $CONTAINER"
			docker start "$CONTAINER" >/dev/null
		fi
		return 0
	fi
	docker image inspect "$IMAGE" >/dev/null 2>&1 ||
		die "image $IMAGE is missing; run 'make image'"
	docker volume inspect "$BUILD_VOLUME" >/dev/null 2>&1 ||
		docker volume create "$BUILD_VOLUME" >/dev/null
	log "creating container $CONTAINER from $IMAGE"
	docker run -d --name "$CONTAINER" \
		--init \
		--privileged \
		--device /dev/kvm \
		--ulimit memlock=-1 \
		-v "$BUILD_VOLUME:/workspace/shirudo/build" \
		-v "$RESULTS_DIR:/results" \
		"$IMAGE" sleep infinity >/dev/null
}

vm_state_dir() {
	printf '/workspace/shirudo/build/test-vm/vms/%s' "$VM_NAME"
}

vm_state_exists() {
	docker exec "$CONTAINER" test -d "$(vm_state_dir)" >/dev/null 2>&1
}

vm_running() {
	docker exec "$CONTAINER" pgrep -f "qemu-system.*vms/$VM_NAME/" >/dev/null 2>&1
}

REGISTRY_PORT="${REGISTRY_PORT:-5055}"
REGISTRY_ROOT="${REGISTRY_ROOT:-/results/registry}"
REGISTRY_PID="/results/registry.pid"
REGISTRY_READY="/results/registry.ready"
REGISTRY_LOG="/results/registry.log"
export REGISTRY_PORT REGISTRY_ROOT REGISTRY_PID REGISTRY_READY REGISTRY_LOG

registry_running() {
	docker exec "$CONTAINER" test -f "$REGISTRY_PID" >/dev/null 2>&1 &&
		docker exec "$CONTAINER" kill -0 "$(docker exec "$CONTAINER" cat "$REGISTRY_PID" 2>/dev/null)" >/dev/null 2>&1
}

registry_start() {
	container_running || die "container $CONTAINER is not running; run 'make up'"
	registry_stop
	docker exec -e REGISTRY_PORT="$REGISTRY_PORT" -e REGISTRY_ROOT="$REGISTRY_ROOT" \
		-e REGISTRY_PID="$REGISTRY_PID" -e REGISTRY_READY="$REGISTRY_READY" \
		-e REGISTRY_LOG="$REGISTRY_LOG" "$CONTAINER" bash -lc '
		set -e
		rm -rf "$REGISTRY_ROOT"
		mkdir -p "$REGISTRY_ROOT"
		nohup python3 /workspace/shirudo/testing/helper/test-oci-registry.py \
			--root "$REGISTRY_ROOT" --host 0.0.0.0 --port "$REGISTRY_PORT" \
			--writable --log "$REGISTRY_LOG" --ready-file "$REGISTRY_READY" \
			>/tmp/shirudo-registry.out 2>&1 &
		echo $! >"$REGISTRY_PID"
	'
	for _ in $(seq 1 50); do
		docker exec "$CONTAINER" test -f "$REGISTRY_READY" >/dev/null 2>&1 && break
		sleep 0.1
	done
	docker exec "$CONTAINER" test -f "$REGISTRY_READY" >/dev/null 2>&1 ||
		die "local OCI registry did not become ready on port $REGISTRY_PORT"
	local code
	code="$(docker exec "$CONTAINER" curl -sS -o /dev/null -w '%{http_code}' "http://127.0.0.1:$REGISTRY_PORT/v2/" 2>/dev/null || true)"
	[[ "$code" == 200 ]] || die "local OCI registry health check failed (HTTP $code)"
	log "local OCI registry ready on port $REGISTRY_PORT (HTTP, no auth; lab only)"
}

registry_stop() {
	local pid
	pid="$(docker exec "$CONTAINER" cat "$REGISTRY_PID" 2>/dev/null || true)"
	if [[ -n "$pid" ]]; then
		docker exec "$CONTAINER" kill "$pid" >/dev/null 2>&1 || true
	fi
	docker exec "$CONTAINER" rm -f "$REGISTRY_PID" "$REGISTRY_READY" >/dev/null 2>&1 || true
}

vm_clean() {
	# A named VM state directory is enough for the upstream vm target to
	# refuse a boot. Do not hide a failed clean: report it, then verify the
	# directory is gone before the caller tries to boot.
	if ! vm_state_exists; then
		return 0
	fi
	local out
	if ! out="$(docker exec -e VM_NAME="$VM_NAME" "$CONTAINER" bash -lc \
		'cd /workspace/shirudo && make -C testing vm-clean' 2>&1)"; then
		printf '%s\n' "$out" >&2
		die "could not clean VM $VM_NAME; stop it manually with 'make -C testing vm-stop VM_NAME=$VM_NAME' and retry"
	fi
	if vm_state_exists; then
		die "VM state still exists after clean: $VM_NAME (check for a concurrent run or a running QEMU)"
	fi
}

vm_boot() {
	docker exec -e VM_NAME="$VM_NAME" "$CONTAINER" bash -lc \
		'cd /workspace/shirudo && make -C testing vm BUILD_CONTAINER=0 LOCAL_STACK=0'
}

vm_ssh() {
	local command="$1"
	docker exec -e VM_SSH_COMMAND="$command" -e VM_NAME="$VM_NAME" "$CONTAINER" bash -lc \
		'cd /workspace/shirudo && make -C testing vm-ssh' 2>&1
}

assert_contains() {
	local haystack="$1" needle="$2" label="$3"
	if ! grep -Fq -- "$needle" <<<"$haystack"; then
		printf '[poc] assertion failed: %s\n' "$label" >&2
		printf '[poc] expected to find: %s\n' "$needle" >&2
		printf '[poc] actual output:\n%s\n' "$haystack" >&2
		return 1
	fi
	log "ok: $label"
}

upstream_head() {
	git -C "$SRC_DIR" rev-parse --short HEAD
}
