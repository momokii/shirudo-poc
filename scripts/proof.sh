#!/usr/bin/env bash
# Shared proof steps for the single-VM and multi-VM E2E entry points.
# shellcheck shell=bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/case-config.sh"

PAYLOAD=""
PROOF_BEFORE_STATE=""
PROOF_AFTER_STATE=""
PROOF_UNLOAD_STATE=""
PROOF_TPM=""
PROOF_AFTER_PROBE=""
VM_LABEL=""
# Read by the single- and multi-VM summaries after proof_vm returns.
export PROOF_BEFORE_STATE PROOF_AFTER_STATE PROOF_UNLOAD_STATE PROOF_TPM PROOF_AFTER_PROBE

vm_log() {
	log "[$VM_LABEL] $*"
}

build_upatch() {
	mkdir -p "$RESULTS_DIR/upatch"
	log_blank
	log "case: $CASE ($CASE_CVE, $CASE_KIND)"
	log "experiment: $CASE_EXPERIMENT"
	log "fix under test: $CASE_FIX"
	log "build: signing the upatch once for every target"
	log_blank
	docker exec -e UPATCH_NAME="$UPATCH_NAME" -e UPATCH_SRC="$UPATCH_SRC" "$CONTAINER" bash -lc '
		cd /workspace/shirudo
		export PATH="$PWD:$PWD/tools/shirudo-build:$PATH"
		KEYS="/tmp/shirudo-test-vm-private-$(id -u)/operator-keys/keys"
		OUT="build/tutorial/${UPATCH_NAME}.upatch"
		UNLOAD="build/tutorial/${UPATCH_NAME}.unload.upatch"
		SRC="$UPATCH_SRC"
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

	log_blank
	log "================ VM: $vm ================"
	log_blank
	vm_log "target: independent VM with its own boot, kernel, vTPM, and TPM evidence"
	vm_log "case: $CASE ($CASE_CVE, $CASE_KIND, $CASE_STATUS)"
	vm_log "experiment: $CASE_EXPERIMENT"
	vm_log "what we try: before the shield, run the unprivileged reproducer and probe; the path should be reachable (SAFE/BROKEN and SPLICE_OK)"
	vm_log "fix under test: $CASE_FIX"
	vm_log "success: $CASE_SUCCESS"
	log_blank

	vm_log "PHASE 1/4 - BEFORE SHIELD: establish that the vulnerable kernel path is reachable without the fix"
	sysctl_out="$(vm_ssh 'sysctl -w crypto.af_alg_restrict=0')"
	assert_contains "$sysctl_out" "crypto.af_alg_restrict = 0" "[$vm] setup: unprivileged AF_ALG is enabled for this demo"

	before_repro="$(run_nobody "$REPRO")"
	before_state="$(printf '%s\n' "$before_repro" | grep -E '^(SAFE|BROKEN)$' | tail -1 || true)"
	case "$before_state" in
	SAFE)
		vm_log "before: SAFE - the path was reachable; this run did not modify the page cache"
		vm_log "note: SAFE is the reproducer's page-cache result, not a claim that the VM is not vulnerable; SPLICE_OK below proves the path is reachable"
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

	log_blank
	vm_log "PHASE 2/4 - LOAD: apply the signed fix and record it in the TPM"
	load_out="$(vm_ssh "shirudo-runtime upatch load /mnt/shirudo-out/$UPATCH_NAME.upatch")"
	assert_contains "$load_out" "signed loader accepted" "[$vm] load: signed loader accepted"
	assert_contains "$load_out" "measured" "[$vm] load: the load was measured into the TPM"

	log_blank
	vm_log "PHASE 3/4 - AFTER LOAD: the same unprivileged attempts must be refused by the fix"
	after_repro="$(run_nobody "$REPRO")"
	assert_contains "$after_repro" "BLOCKED" "[$vm] after: BLOCKED means the AF_ALG path was refused"

	after_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
	assert_contains "$after_probe" "$EXPECT_AFTER_PROBE" "[$vm] after: expected $EXPECT_AFTER_PROBE from the case probe"

	log_blank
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

	log_blank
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
	PROOF_AFTER_PROBE="$EXPECT_AFTER_PROBE"
	log_blank
	vm_log "RESULT: before=$before_state | loaded=BLOCKED (probe=$EXPECT_AFTER_PROBE) | unloaded=$after_unload_state | tpm=ok"
	log "================ VM: $vm proof PASS ================"
	log_blank
}
