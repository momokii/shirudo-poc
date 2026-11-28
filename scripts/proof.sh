#!/usr/bin/env bash
# Shared proof steps for the single-VM and multi-VM E2E entry points.
# shellcheck shell=bash
set -euo pipefail

UPATCH_NAME="${UPATCH_NAME:-cve-2026-31431-alg-splice-block}"
REPRO="${REPRO:-/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-repro.py}"
PROBE="${PROBE:-/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-splice-probe.py}"
PAYLOAD=""

build_upatch() {
	mkdir -p "$RESULTS_DIR/upatch"
	log "building and signing the CVE upatch"
	docker exec -e UPATCH_NAME="$UPATCH_NAME" "$CONTAINER" bash -lc '
		cd /workspace/shirudo
		export PATH="$PWD:$PWD/tools/shirudo-build:$PATH"
		KEYS="/tmp/shirudo-test-vm-private-$(id -u)/operator-keys/keys"
		OUT="build/tutorial/${UPATCH_NAME}.upatch"
		UNLOAD="build/tutorial/${UPATCH_NAME}.unload.upatch"
		SRC="upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/mitigation/cve-2026-31431-alg-splice-block.bpf.c"
		mkdir -p build/tutorial /results/upatch
		rm -f "$OUT" "$UNLOAD"
		shirudo build "$SRC" --name "$UPATCH_NAME" \
			--keys-dir "$KEYS" --vmlinux vendor/linux/vmlinux.h \
			--extra-cflags "-I$PWD/vendor/libbpf" -o "$OUT"
		PAYLOAD=$(shirudo upatch info --json "$OUT" | jq -r .payload_sha256)
		shirudo build --unload "$UPATCH_NAME" \
			--payload-sha256 "$PAYLOAD" --keys-dir "$KEYS" -o "$UNLOAD"
		cp "$OUT" "$UNLOAD" /results/upatch/
		printf "%s\n" "$PAYLOAD" >/results/upatch/payload.txt
		cp /results/upatch/payload.txt /results/e2e-payload.txt
	'
	docker exec "$CONTAINER" bash -lc 'chmod 644 /results/upatch/* /results/e2e-payload.txt'
	PAYLOAD="$(docker exec "$CONTAINER" cat /results/upatch/payload.txt)"
	[[ -n "$PAYLOAD" ]] || die "could not read the built payload digest"
}

copy_upatch_to_vm() {
	local vm="$1"
	docker exec -e VM_NAME="$vm" "$CONTAINER" bash -lc '
		dir="/workspace/shirudo/build/test-vm/vms/$VM_NAME/result"
		mkdir -p "$dir"
		cp /results/upatch/*.upatch "$dir/"
	'
}

run_nobody() {
	vm_ssh "su -s /bin/sh nobody -c 'python3 $1'"
}

# Run the complete behavioural and attestation proof on an already-booted VM.
# The caller supplies a result prefix such as "e2e" or
# "multi/poc-fleet-canary"; files land in results/<prefix>-{ev,predict,verify}.
proof_vm() {
	local vm="$1"
	local prefix="$2"
	VM_NAME="$vm"
	export VM_NAME

	log "running the proof on VM $vm"
	sysctl_out="$(vm_ssh 'sysctl -w crypto.af_alg_restrict=0')"
	assert_contains "$sysctl_out" "crypto.af_alg_restrict = 0" "unprivileged AF_ALG is enabled"

	before_repro="$(run_nobody "$REPRO")"
	before_state="$(printf '%s\n' "$before_repro" | grep -E '^(SAFE|BROKEN)$' | tail -1 || true)"
	case "$before_state" in
	SAFE | BROKEN) log "ok: reproducer reaches the path before load ($before_state)" ;;
	*) die "reproducer before load: expected SAFE or BROKEN, got: $before_repro" ;;
	esac

	before_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
	assert_contains "$before_probe" "SPLICE_OK" "splice is allowed before load"

	load_out="$(vm_ssh "shirudo-runtime upatch load /mnt/shirudo-out/$UPATCH_NAME.upatch")"
	assert_contains "$load_out" "signed loader accepted" "signed loader accepted"
	assert_contains "$load_out" "measured" "load is measured into the TPM"

	after_repro="$(run_nobody "$REPRO")"
	assert_contains "$after_repro" "BLOCKED" "reproducer is blocked after load"

	after_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
	assert_contains "$after_probe" "SPLICE_BLOCKED" "zero-copy splice is blocked after load"

	unload_out="$(vm_ssh "shirudo-runtime upatch unload /mnt/shirudo-out/$UPATCH_NAME.unload.upatch")"
	assert_contains "$unload_out" "measured" "unload is measured into the TPM"

	after_unload_repro="$(run_nobody "$REPRO")"
	after_unload_state="$(printf '%s\n' "$after_unload_repro" | grep -E '^(SAFE|BROKEN)$' | tail -1 || true)"
	[[ "$after_unload_state" == "$before_state" ]] ||
		die "reproducer after unload: expected $before_state, got: $after_unload_repro"
	log "ok: reproducer returns to $before_state after unload"

	after_unload_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
	assert_contains "$after_unload_probe" "SPLICE_OK" "splice is allowed after unload"

	log "collecting TPM evidence on $vm and verifying it offline"
	NONCE="$(openssl rand -hex 16)"
	vm_ssh "shirudo-runtime attest --nonce=$NONCE --output=/mnt/shirudo-out/attest-ev.json" >/dev/null

	attest_out="$(docker exec -e VM_NAME="$vm" -e NONCE="$NONCE" -e UPATCH_NAME="$UPATCH_NAME" \
		-e PREFIX="$prefix" -e PAYLOAD="$PAYLOAD" "$CONTAINER" bash -lc '
		cd /workspace/shirudo
		export PATH="$PWD:$PWD/tools/shirudo-build:$PATH"
		KEYS="/tmp/shirudo-test-vm-private-$(id -u)/operator-keys/keys"
		OWN="build/test-vm/host-bundle-bpf-next-verity/fixtures/own.der"
		EV="build/test-vm/vms/$VM_NAME/result/attest-ev.json"
		OUT_DIR="/results/$(dirname "$PREFIX")"
		mkdir -p "$OUT_DIR"
		shirudo attest predict --cert="$KEYS/cert.der" --cert="$OWN" \
			--event=load:$UPATCH_NAME="$PAYLOAD" \
			--event=unload:$UPATCH_NAME="$PAYLOAD" >/tmp/predict.txt
		CHAIN=$(awk "/register_after_events:/ {print \$2}" /tmp/predict.txt)
		shirudo attest verify --evidence="$EV" --nonce="$NONCE" \
			--ak-name="$(jq -r .ak.name "$EV")" --expect-chain="$CHAIN" >/tmp/verify.txt
		cp "$EV" "/results/${PREFIX}-ev.json"
		cp /tmp/predict.txt "/results/${PREFIX}-predict.txt"
		cp /tmp/verify.txt "/results/${PREFIX}-verify.txt"
		cat /tmp/verify.txt
	' 2>&1)"
	assert_contains "$attest_out" "verdict: ok" "TPM attestation verdict on $vm"
	docker exec "$CONTAINER" chmod 644 \
		"/results/${prefix}-ev.json" "/results/${prefix}-predict.txt" "/results/${prefix}-verify.txt"
	log "ok: VM $vm proof PASS"
}
