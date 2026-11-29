#!/usr/bin/env bash
# Shared proof steps for the single-VM and multi-VM E2E entry points.
# shellcheck shell=bash
set -euo pipefail

UPATCH_NAME="${UPATCH_NAME:-cve-2026-31431-alg-splice-block}"
REPRO="${REPRO:-/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-repro.py}"
PROBE="${PROBE:-/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-splice-probe.py}"
PAYLOAD=""
PROOF_BEFORE_STATE=""
PROOF_AFTER_STATE=""
PROOF_UNLOAD_STATE=""
PROOF_TPM=""
VM_LABEL=""
# Read by the single- and multi-VM summaries after proof_vm returns.
export PROOF_BEFORE_STATE PROOF_AFTER_STATE PROOF_UNLOAD_STATE PROOF_TPM

vm_log() {
	log "[$VM_LABEL] $*"
}

build_upatch() {
	mkdir -p "$RESULTS_DIR/upatch"
	log "experiment: CVE-2026-31431 - an unprivileged AF_ALG zero-copy splice can make a failed decrypt write into page cache it does not own"
	log "fix under test: signed BPF LSM upatch that refuses AF_ALG MSG_SPLICE_PAGES while leaving ordinary copying AF_ALG working"
	log "build: signing the upatch once for every target"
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
	log "[$vm] artifact: copied the same signed upatch into the VM share"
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
	VM_LABEL="$vm"
	export VM_NAME

	log "================ VM: $vm ================"
	vm_log "target: independent VM with its own boot, kernel, vTPM, and TPM evidence"
	vm_log "experiment: CVE-2026-31431 - the failed-decrypt write-back is reachable only when foreign page-cache pages are aliased into an AF_ALG socket by a zero-copy splice"
	vm_log "what we try: before the shield, run the unprivileged reproducer and probe; the path should be reachable (SAFE/BROKEN and SPLICE_OK)"
	vm_log "fix under test: signed BPF LSM upatch $UPATCH_NAME refuses AF_ALG MSG_SPLICE_PAGES; ordinary copying sendmsg stays allowed"
	vm_log "success: with the shield loaded the same attack is BLOCKED; after unload the before state returns; the TPM measures both changes"

	vm_log "PHASE 1/4 - BEFORE SHIELD: establish that the vulnerable kernel path is reachable without the fix"
	sysctl_out="$(vm_ssh 'sysctl -w crypto.af_alg_restrict=0')"
	assert_contains "$sysctl_out" "crypto.af_alg_restrict = 0" "[$vm] setup: unprivileged AF_ALG is enabled for this demo"

	before_repro="$(run_nobody "$REPRO")"
	before_state="$(printf '%s\n' "$before_repro" | grep -E '^(SAFE|BROKEN)$' | tail -1 || true)"
	case "$before_state" in
	SAFE)
		vm_log "before: SAFE - the path was reachable; this run did not modify the page cache"
		;;
	BROKEN)
		vm_log "before: BROKEN - the path was reachable and this run modified the page cache"
		;;
	*)
		die "reproducer before load on $vm: expected SAFE or BROKEN, got: $before_repro"
		;;
	esac

	before_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
	assert_contains "$before_probe" "SPLICE_OK" "[$vm] before: SPLICE_OK means the zero-copy splice is allowed"

	vm_log "PHASE 2/4 - LOAD: apply the signed fix and record it in the TPM"
	load_out="$(vm_ssh "shirudo-runtime upatch load /mnt/shirudo-out/$UPATCH_NAME.upatch")"
	assert_contains "$load_out" "signed loader accepted" "[$vm] load: signed loader accepted"
	assert_contains "$load_out" "measured" "[$vm] load: the load was measured into the TPM"

	vm_log "PHASE 3/4 - AFTER LOAD: the same unprivileged attempts must be refused by the fix"
	after_repro="$(run_nobody "$REPRO")"
	assert_contains "$after_repro" "BLOCKED" "[$vm] after: BLOCKED means the AF_ALG path was refused"

	after_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
	assert_contains "$after_probe" "SPLICE_BLOCKED" "[$vm] after: SPLICE_BLOCKED means sendmsg works but the splice is refused"

	vm_log "PHASE 4/4 - UNLOAD: remove the fix and prove the original state returns"
	unload_out="$(vm_ssh "shirudo-runtime upatch unload /mnt/shirudo-out/$UPATCH_NAME.unload.upatch")"
	assert_contains "$unload_out" "measured" "[$vm] unload: the unload was measured into the TPM"

	after_unload_repro="$(run_nobody "$REPRO")"
	after_unload_state="$(printf '%s\n' "$after_unload_repro" | grep -E '^(SAFE|BROKEN)$' | tail -1 || true)"
	[[ "$after_unload_state" == "$before_state" ]] ||
		die "reproducer after unload on $vm: expected $before_state, got: $after_unload_repro"
	vm_log "unload: $after_unload_state - matches the before state ($before_state); no residual difference"

	after_unload_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
	assert_contains "$after_unload_probe" "SPLICE_OK" "[$vm] unload: SPLICE_OK means the path is open again"

	vm_log "TPM: collecting evidence and verifying it offline"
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
	assert_contains "$attest_out" "verdict: ok" "[$vm] TPM: verdict ok"
	docker exec "$CONTAINER" chmod 644 \
		"/results/${prefix}-ev.json" "/results/${prefix}-predict.txt" "/results/${prefix}-verify.txt"

	PROOF_BEFORE_STATE="$before_state"
	PROOF_AFTER_STATE="BLOCKED"
	PROOF_UNLOAD_STATE="$after_unload_state"
	PROOF_TPM="ok"
	vm_log "RESULT: before=$before_state | loaded=BLOCKED | unloaded=$after_unload_state | tpm=ok"
	log "================ VM: $vm proof PASS ================"
}
