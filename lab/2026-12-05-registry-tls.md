# Registry TLS/auth E2E — 2026-12-05

## What was tested

`make e2e-registry-tls` on one fresh target (`poc-tls`) with the local OCI
fixture behind a Python TLS + Basic-auth terminator, pinned upstream `4973f9b`.

The proxy terminates HTTPS on `5443`, requires Basic auth, and forwards to the
existing HTTP fixture on `5055`. The server certificate has SANs for
`127.0.0.1`, `10.0.2.2`, and `registry.test`.

## Result

```text
Shirudo PoC registry TLS/auth E2E: PASS
date: 2026-12-05T04:19:22Z
vm_count: 1
delivery: oci-direct-tag-over-https-basic-auth
registry: 10.0.2.2:5443 (lab TLS proxy -> HTTP fixture)
package: shirudo/tls:1.0.0
payload: 900dd5ead2073ae2d4a5ffbbbaef043e170e9994bfb5ada0daeed9698b575120
auth: Basic (lab-only throwaway credentials)
no_auth: refused, no upatch loaded
wrong_ca: refused, no upatch loaded
vm: poc-tls result: before=SAFE -> good_install=BLOCKED/SPLICE_BLOCKED -> uninstalled=SAFE -> tpm=ok
```

Observed refusals:

```text
# no credentials
bpm install: Permission denied

# wrong CA
bpm OCI request https://10.0.2.2:5443/v2/shirudo/tls/manifests/1.0.0:
SSL certificate OpenSSL verify result: unable to get local issuer certificate (20)
```

The proxy log shows the no-credential request returned HTTP 401. The
`Permission denied` line is the client's mapping of that 401.

After both refusals, `shirudo-runtime upatch list --json` was:

```json
{"schema":1,"upatches":[]}
```

The good HTTPS pull then loaded, blocked the reproducer, uninstalled, restored
the before state, and verified `verdict: ok`.

## Mistakes found and fixed during the run

1. A manual proxy from an earlier smoke test was still holding port `5443`.
   The E2E now kills a stale proxy for its own TLS port before starting and in
   cleanup. It also fails with an explicit "not ready" message if the port is
   still occupied.
2. The TLS material directory was created by root inside the container, so the
   host shell could not write the refusal evidence. The directory is now
   writable by the host for the run.
3. The proxy script was copied into the container after the first start attempt.
   The copy now happens before the proxy starts.

## What this does not prove

- bearer-token/OIDC auth, credential helpers, or mTLS;
- expired-certificate, hostname-mismatch, or protocol-downgrade behavior;
- production CA rotation/revocation;
- signed-index subscription;
- registry HA, rate limits, audit logs, or production hardening.

## Evidence

- `results/registry-tls-summary.txt`
- `results/registry-tls/no-auth.txt`
- `results/registry-tls/wrong-ca.txt`
- `results/registry-tls/predict.txt`
- `results/registry-tls/verify.txt`
- `results/registry-tls/ev.json`
- `results/registry-tls/proxy.log`

## Command

```bash
make e2e-registry-tls
# or
./shirudo-lab e2e-registry-tls
```
