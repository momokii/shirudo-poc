#!/usr/bin/env bash
# Registry TLS/auth E2E: push and pull a signed package through an HTTPS
# terminator with Basic auth, then prove missing credentials and a wrong CA
# are refused before anything loads.
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_docker
require_cmd openssl
ensure_checkout
ensure_container
container_running || die "container $CONTAINER is not running; run 'make up'"

VM_NAME="${TLS_VM_NAME:-poc-tls}"
REGISTRY_TLS_PORT="${REGISTRY_TLS_PORT:-5443}"
TLS_DIR="${REGISTRY_TLS_DIR:-/results/registry-tls}"
TLS_USER="lab"
TLS_PASSWORD="lab-only"
PACKAGE_NAME="cve-2026-31431-alg-splice-block"
PACKAGE_VERSION="1.0.0"
PACKAGE_REPO="shirudo/tls"
REPRO="/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-repro.py"
PROBE="/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-splice-probe.py"
KEYS="/tmp/shirudo-test-vm-private-0/operator-keys/keys"
PROXY_PID="$TLS_DIR/proxy.pid"
PAYLOAD=""

cleanup() {
	local rc=$?
	if [[ -f "$PROXY_PID" ]]; then
		docker exec "$CONTAINER" bash -lc "kill \$(cat '$PROXY_PID') 2>/dev/null || true; rm -f '$PROXY_PID'" >/dev/null 2>&1 || true
	fi
	docker exec "$CONTAINER" bash -lc "pkill -f '[r]egistry-tls-proxy.py --listen-port $REGISTRY_TLS_PORT' 2>/dev/null || true" >/dev/null 2>&1 || true
	if [[ "${KEEP_REGISTRY:-0}" != 1 ]]; then
		registry_stop
	fi
	if [[ "${KEEP_VM:-0}" != 1 ]]; then
		vm_clean
	fi
	log_section "FINAL LAB STATE"
	if [[ "${KEEP_VM:-0}" == 1 ]]; then
		log "target VMs: 1 kept ($VM_NAME)"
	else
		log "target VMs: 0 (cleaned)"
	fi
	if [[ "${KEEP_REGISTRY:-0}" == 1 ]]; then
		log "registry: HTTP fixture and TLS proxy left running on ports $REGISTRY_PORT/$REGISTRY_TLS_PORT"
	else
		log "registry: HTTP fixture and TLS proxy stopped"
	fi
	exit "$rc"
}
trap cleanup EXIT

log_section "REGISTRY TLS/AUTH E2E: HTTPS plus Basic auth"
log "what this test does:"
log "  1. generate a throwaway CA and server certificate for 127.0.0.1 and 10.0.2.2"
log "  2. start a local TLS + Basic-auth terminator in front of the HTTP fixture"
log "  3. push a signed package and index through HTTPS with credentials"
log "  4. prove no credentials and a wrong CA are refused with no load"
log "  5. install the good package through HTTPS, block, uninstall, verify TPM"
log "what success looks like:"
log "  no auth: refused; wrong CA: refused; upatch list empty after both"
log "  good pull: BLOCKED/SPLICE_BLOCKED -> SAFE -> tpm=ok"
log "important limit:"
log "  this is a lab TLS terminator and Basic auth, not a production registry gateway"
log "LAB TOPOLOGY:"
log "  operator: Docker container $CONTAINER (build, push, TLS proxy)"
log "  registry: HTTP fixture on $REGISTRY_PORT behind a TLS proxy on $REGISTRY_TLS_PORT"
log "  target VMs: 1 ($VM_NAME)"
log "  target agent: none; the target runs bpm install/uninstall"
if [[ "${KEEP_VM:-0}" == 1 ]]; then
	log "  VM count at end: 1 target VM kept; registry kept only with --keep-registry"
else
	log "  VM count at end: 0 target VMs (cleaned); registry and proxy stopped"
fi

mkdir -p "$RESULTS_DIR/registry-tls"
rm -f "$RESULTS_DIR/registry-tls"/*.txt "$RESULTS_DIR/registry-tls"/*.json 2>/dev/null || true
log "removing previous TLS E2E VM state: $VM_NAME"
vm_clean

log "starting the HTTP registry fixture"
registry_start

log_section "STEP 1/5: TLS material and proxy"
docker cp scripts/registry-tls-proxy.py "$CONTAINER:/results/registry-tls-proxy.py" >/dev/null
docker exec -e TLS_DIR="$TLS_DIR" -e TLS_USER="$TLS_USER" -e TLS_PASSWORD="$TLS_PASSWORD" \
	-e REGISTRY_PORT="$REGISTRY_PORT" -e REGISTRY_TLS_PORT="$REGISTRY_TLS_PORT" "$CONTAINER" bash -lc '
	set -e
	rm -rf "$TLS_DIR"
	mkdir -p "$TLS_DIR"
	cd "$TLS_DIR"
	openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.pem -days 1 \
		-subj "/CN=shirudo-lab-ca" \
		-addext "basicConstraints=critical,CA:TRUE" >/dev/null 2>&1
	openssl req -newkey rsa:2048 -nodes -keyout server.key -out server.csr \
		-subj "/CN=registry.test" >/dev/null 2>&1
	printf "subjectAltName=DNS:registry.test,IP:127.0.0.1,IP:10.0.2.2\n" >server.ext
	openssl x509 -req -in server.csr -CA ca.pem -CAkey ca.key -CAcreateserial \
		-out server.pem -days 1 -extfile server.ext >/dev/null 2>&1
	# A deliberately unrelated CA, used to prove the target rejects it.
	openssl req -x509 -newkey rsa:2048 -nodes -keyout wrong.key -out wrong-ca.pem -days 1 \
		-subj "/CN=wrong-ca" >/dev/null 2>&1
	chmod 644 ca.pem wrong-ca.pem server.pem server.key
	# The host shell writes the refusal evidence here too.
	chmod 777 "$TLS_DIR"
'
docker exec -e TLS_DIR="$TLS_DIR" -e TLS_USER="$TLS_USER" -e TLS_PASSWORD="$TLS_PASSWORD" \
	-e REGISTRY_PORT="$REGISTRY_PORT" -e REGISTRY_TLS_PORT="$REGISTRY_TLS_PORT" "$CONTAINER" bash -lc '
	set -e
	if [ -f "$TLS_DIR/proxy.pid" ]; then
		kill "$(cat "$TLS_DIR/proxy.pid")" 2>/dev/null || true
		rm -f "$TLS_DIR/proxy.pid"
	fi
	pkill -f "[r]egistry-tls-proxy.py --listen-port $REGISTRY_TLS_PORT" 2>/dev/null || true
	nohup python3 /results/registry-tls-proxy.py \
		--listen-port "$REGISTRY_TLS_PORT" --backend-port "$REGISTRY_PORT" \
		--cert "$TLS_DIR/server.pem" --key "$TLS_DIR/server.key" \
		--username "$TLS_USER" --password "$TLS_PASSWORD" \
		>"$TLS_DIR/proxy.log" 2>&1 &
	echo $! >"$TLS_DIR/proxy.pid"
'
for _ in $(seq 1 50); do
	code="$(docker exec "$CONTAINER" curl -sS --max-time 2 \
		--cacert "$TLS_DIR/ca.pem" -u "$TLS_USER:$TLS_PASSWORD" \
		-o /dev/null -w '%{http_code}' "https://127.0.0.1:$REGISTRY_TLS_PORT/v2/" 2>/dev/null || true)"
	[[ "$code" == 200 ]] && break
	sleep 0.1
done
[[ "$code" == 200 ]] || die "TLS proxy is not ready (HTTP $code)"
log "TLS proxy ready on 127.0.0.1:$REGISTRY_TLS_PORT -> 127.0.0.1:$REGISTRY_PORT"

log_section "STEP 2/5: build, push, and verify the signed package"
docker exec -e PACKAGE_NAME="$PACKAGE_NAME" -e PACKAGE_VERSION="$PACKAGE_VERSION" \
	-e KEYS="$KEYS" "$CONTAINER" bash -lc '
	set -e
	rm -rf /tmp/registry-tls-pkg /tmp/registry-tls-extract
	cp -a /workspace/shirudo/upatches/kernel-cve /tmp/registry-tls-pkg
	ln -s /workspace/shirudo/vendor /tmp/registry-tls-pkg/vendor
	ln -s /workspace/shirudo/bpf /tmp/registry-tls-pkg/bpf
	printf "# Registry TLS E2E fixture package\n" >/tmp/registry-tls-pkg/README.md
	cd /tmp/registry-tls-pkg
	/workspace/shirudo/tools/shirudo-build/shirudo-build bpm build . \
		--version "$PACKAGE_VERSION" \
		--file "$PACKAGE_NAME.bee" \
		--keys-dir "$KEYS" \
		--vmlinux /workspace/shirudo/vendor/linux/vmlinux.h
	cp "$PACKAGE_NAME-$PACKAGE_VERSION.bee" /results/registry-tls-package.bee
	mkdir -p /tmp/registry-tls-extract
	tar xzf /results/registry-tls-package.bee -C /tmp/registry-tls-extract
	UPATCH="/tmp/registry-tls-extract/$PACKAGE_NAME-$PACKAGE_VERSION/upatches/$PACKAGE_NAME.upatch"
	PAYLOAD=$(/workspace/shirudo/shirudo upatch info --json "$UPATCH" | jq -r .payload_sha256)
	printf "%s\n" "$PAYLOAD" >/results/registry-tls/payload.txt
'
PAYLOAD="$(docker exec "$CONTAINER" cat /results/registry-tls/payload.txt)"
[[ "$PAYLOAD" =~ ^[0-9a-f]{64}$ ]] || die "could not read package payload digest"

docker exec -e PACKAGE_NAME="$PACKAGE_NAME" -e PACKAGE_REPO="$PACKAGE_REPO" \
	-e REGISTRY_TLS_PORT="$REGISTRY_TLS_PORT" -e TLS_DIR="$TLS_DIR" \
	-e TLS_USER="$TLS_USER" -e TLS_PASSWORD="$TLS_PASSWORD" -e KEYS="$KEYS" "$CONTAINER" bash -lc '
	set -e
	export BPM_OCI_SCHEME=https
	export BPM_OCI_CA_FILE="$TLS_DIR/ca.pem"
	export BPM_OCI_USERNAME="$TLS_USER"
	export BPM_OCI_PASSWORD="$TLS_PASSWORD"
	export REGISTRY_AUTH_FILE=/tmp/absent-auth.json
	export NO_PROXY=127.0.0.1 no_proxy=127.0.0.1
	/workspace/shirudo/tools/shirudo-build/shirudo-build bpm push \
		/results/registry-tls-package.bee "oci://127.0.0.1:$REGISTRY_TLS_PORT/$PACKAGE_REPO" \
		--keys-dir "$KEYS" --new-index
'
for path in "$PACKAGE_REPO/manifests/$PACKAGE_VERSION" "shirudo/bpm-index/manifests/stable"; do
	code="$(docker exec "$CONTAINER" curl -sS -o /dev/null -w '%{http_code}' \
		--cacert "$TLS_DIR/ca.pem" -u "$TLS_USER:$TLS_PASSWORD" \
		"https://127.0.0.1:$REGISTRY_TLS_PORT/v2/$path" 2>/dev/null || true)"
	[[ "$code" == 200 ]] || die "TLS registry does not serve $path (HTTP $code)"
done
log "TLS registry serves the package and signed index"

log "booting target VM $VM_NAME"
vm_boot
log "VM $VM_NAME is ready"

log_section "STEP 3/5: target baseline and credential/TLS refusals"
sysctl_out="$(vm_ssh 'sysctl -w crypto.af_alg_restrict=0')"
assert_contains "$sysctl_out" "crypto.af_alg_restrict = 0" "[$VM_NAME] unprivileged AF_ALG is enabled"
before_repro="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $REPRO'")"
before_state="$(printf '%s\n' "$before_repro" | grep -E '^(SAFE|BROKEN)$' | tail -1 || true)"
case "$before_state" in
SAFE | BROKEN) log "ok: [$VM_NAME] before install: $before_state (vulnerable path reachable)" ;;
*) die "reproducer before install on $VM_NAME: expected SAFE or BROKEN, got: $before_repro" ;;
esac
before_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
assert_contains "$before_probe" "SPLICE_OK" "[$VM_NAME] before install: splice is allowed"

# /mnt/shirudo-out is the VM's result share.
docker exec -e VM_NAME="$VM_NAME" -e TLS_DIR="$TLS_DIR" "$CONTAINER" bash -lc '
	dir="/workspace/shirudo/build/test-vm/vms/$VM_NAME/result"
	mkdir -p "$dir"
	cp "$TLS_DIR/ca.pem" "$dir/ca.pem"
	cp "$TLS_DIR/wrong-ca.pem" "$dir/wrong-ca.pem"
	chmod 644 "$dir/ca.pem" "$dir/wrong-ca.pem"
'

assert_no_loaded() {
	local list
	list="$(vm_ssh 'shirudo-runtime upatch list --json')"
	assert_contains "$list" '"upatches":[]' "[$VM_NAME] no upatch is loaded"
}

log_section "NEGATIVE 1/2: no credentials is refused"
if noauth_out="$(vm_ssh "BPM_OCI_SCHEME=https BPM_OCI_CA_FILE=/mnt/shirudo-out/ca.pem REGISTRY_AUTH_FILE=/tmp/absent-auth.json NO_PROXY=10.0.2.2 no_proxy=10.0.2.2 shirudo-runtime bpm install oci://10.0.2.2:$REGISTRY_TLS_PORT/$PACKAGE_REPO:$PACKAGE_VERSION")"; then
	die "pull without credentials unexpectedly succeeded"
fi
printf '%s\n' "$noauth_out" >"$RESULTS_DIR/registry-tls/no-auth.txt"
[[ -n "$noauth_out" ]] || die "pull without credentials failed without an error message"
log "ok: [$VM_NAME] pull without credentials was refused"
assert_no_loaded

log_section "NEGATIVE 2/2: wrong CA is refused"
if wrongca_out="$(vm_ssh "BPM_OCI_SCHEME=https BPM_OCI_CA_FILE=/mnt/shirudo-out/wrong-ca.pem BPM_OCI_USERNAME=$TLS_USER BPM_OCI_PASSWORD=$TLS_PASSWORD NO_PROXY=10.0.2.2 no_proxy=10.0.2.2 shirudo-runtime bpm install oci://10.0.2.2:$REGISTRY_TLS_PORT/$PACKAGE_REPO:$PACKAGE_VERSION")"; then
	die "pull with the wrong CA unexpectedly succeeded"
fi
printf '%s\n' "$wrongca_out" >"$RESULTS_DIR/registry-tls/wrong-ca.txt"
[[ -n "$wrongca_out" ]] || die "pull with the wrong CA failed without an error message"
log "ok: [$VM_NAME] pull with the wrong CA was refused"
assert_no_loaded

log_section "STEP 4/5: good HTTPS pull, block, uninstall, recovery"
log "[$VM_NAME] installing the trusted package through HTTPS"
install_out="$(vm_ssh "BPM_OCI_SCHEME=https BPM_OCI_CA_FILE=/mnt/shirudo-out/ca.pem BPM_OCI_USERNAME=$TLS_USER BPM_OCI_PASSWORD=$TLS_PASSWORD NO_PROXY=10.0.2.2 no_proxy=10.0.2.2 shirudo-runtime bpm install oci://10.0.2.2:$REGISTRY_TLS_PORT/$PACKAGE_REPO:$PACKAGE_VERSION")"
assert_contains "$install_out" "signed loader accepted" "[$VM_NAME] TLS install: signed loader accepted"
assert_contains "$install_out" "measured" "[$VM_NAME] TLS install: load is measured"
after_repro="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $REPRO'")"
assert_contains "$after_repro" "BLOCKED" "[$VM_NAME] after TLS install: reproducer is blocked"
after_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
assert_contains "$after_probe" "SPLICE_BLOCKED" "[$VM_NAME] after TLS install: splice is blocked"

log "[$VM_NAME] uninstalling through the registry"
uninstall_out="$(vm_ssh "BPM_OCI_SCHEME=https BPM_OCI_CA_FILE=/mnt/shirudo-out/ca.pem BPM_OCI_USERNAME=$TLS_USER BPM_OCI_PASSWORD=$TLS_PASSWORD NO_PROXY=10.0.2.2 no_proxy=10.0.2.2 shirudo-runtime bpm uninstall $PACKAGE_NAME")"
assert_contains "$uninstall_out" "measured" "[$VM_NAME] TLS uninstall: unload is measured"
assert_contains "$uninstall_out" "detached and unpinned" "[$VM_NAME] TLS uninstall: upatch detached"
after_unload_repro="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $REPRO'")"
after_unload_state="$(printf '%s\n' "$after_unload_repro" | grep -E '^(SAFE|BROKEN)$' | tail -1 || true)"
[[ "$after_unload_state" == "$before_state" ]] ||
	die "reproducer after uninstall on $VM_NAME: expected $before_state, got: $after_unload_repro"
after_unload_probe="$(vm_ssh "su -s /bin/sh nobody -c 'python3 $PROBE'")"
assert_contains "$after_unload_probe" "SPLICE_OK" "[$VM_NAME] after uninstall: splice is allowed again"

log_section "STEP 5/5: TPM evidence and summary"
NONCE="$(openssl rand -hex 16)"
vm_ssh "shirudo-runtime attest --nonce=$NONCE --output=/mnt/shirudo-out/registry-tls-ev.json" >/dev/null
attest_out="$(docker exec -e NONCE="$NONCE" -e PAYLOAD="$PAYLOAD" \
	-e PACKAGE_NAME="$PACKAGE_NAME" -e VM_NAME="$VM_NAME" "$CONTAINER" bash -lc '
	set -e
	cd /workspace/shirudo
	export PATH="$PWD:$PWD/tools/shirudo-build:$PATH"
	KEYS="/tmp/shirudo-test-vm-private-$(id -u)/operator-keys/keys"
	OWN="build/test-vm/host-bundle-bpf-next-verity/fixtures/own.der"
	EV="build/test-vm/vms/$VM_NAME/result/registry-tls-ev.json"
	OUT_DIR="/results/registry-tls"
	mkdir -p "$OUT_DIR"
	shirudo attest predict --cert="$KEYS/cert.der" --cert="$OWN" \
		--event=load:$PACKAGE_NAME="$PAYLOAD" \
		--event=unload:$PACKAGE_NAME="$PAYLOAD" >/tmp/registry-tls-predict.txt
	CHAIN=$(awk "/register_after_events:/ {print \$2}" /tmp/registry-tls-predict.txt)
	shirudo attest verify --evidence="$EV" --nonce="$NONCE" \
		--ak-name="$(jq -r .ak.name "$EV")" --expect-chain="$CHAIN" >/tmp/registry-tls-verify.txt
	cp "$EV" "$OUT_DIR/ev.json"
	cp /tmp/registry-tls-predict.txt "$OUT_DIR/predict.txt"
	cp /tmp/registry-tls-verify.txt "$OUT_DIR/verify.txt"
	cat /tmp/registry-tls-verify.txt
' 2>&1)"
assert_contains "$attest_out" "verdict: ok" "[$VM_NAME] TPM verdict"
docker exec "$CONTAINER" chmod 644 \
	"/results/registry-tls/ev.json" "/results/registry-tls/predict.txt" "/results/registry-tls/verify.txt"

{
	printf 'Shirudo PoC registry TLS/auth E2E: PASS\n'
	printf 'date: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	printf 'vm_count: 1\n'
	printf 'delivery: oci-direct-tag-over-https-basic-auth\n'
	printf 'registry: 10.0.2.2:%s (lab TLS proxy -> HTTP fixture)\n' "$REGISTRY_TLS_PORT"
	printf 'package: %s:%s\n' "$PACKAGE_REPO" "$PACKAGE_VERSION"
	printf 'payload: %s\n' "$PAYLOAD"
	printf 'auth: Basic (lab-only throwaway credentials)\n'
	printf 'no_auth: refused, no upatch loaded\n'
	printf 'wrong_ca: refused, no upatch loaded\n'
	printf 'vm: %s result: before=%s -> good_install=BLOCKED/SPLICE_BLOCKED -> uninstalled=%s -> tpm=ok\n' \
		"$VM_NAME" "$before_state" "$after_unload_state"
} | tee "$RESULTS_DIR/registry-tls-summary.txt"

log "registry TLS/auth E2E PASS; evidence is in results/registry-tls/"
