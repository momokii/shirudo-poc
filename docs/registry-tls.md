# Registry TLS and Basic auth

The base registry proofs use the upstream fixture over **HTTP with no auth**.
This proof puts a local TLS terminator with Basic auth in front of that fixture
and checks both success and failure behavior.

```bash
make e2e-registry-tls
# or
bash shirudo-lab e2e-registry-tls
```

The terminator is a small Python proxy in this repo. It is a lab component, not
a production registry gateway. `[repo]`

## What runs

```text
operator container
  ├─ HTTP OCI fixture        127.0.0.1:5055
  └─ TLS + Basic proxy       0.0.0.0:5443  ->  127.0.0.1:5055

target VM
  └─ bpm install https://10.0.2.2:5443/shirudo/tls:1.0.0
       CA:     /mnt/shirudo-out/ca.pem
       creds:  BPM_OCI_USERNAME / BPM_OCI_PASSWORD
```

The proxy:

- requires `Authorization: Basic ...`;
- terminates TLS with a throwaway CA/server certificate;
- forwards the request to the existing HTTP fixture;
- strips the client `Authorization` header before forwarding.

The certificate has SANs for `127.0.0.1`, `10.0.2.2`, and `registry.test`, so the
operator can use loopback and the target can use QEMU's host gateway. `[repo]`

## What is asserted

| Case | Expected | Observed in the lab |
|---|---|---|
| Push with CA + credentials | Package and index published | `bpm push` succeeds; manifest HTTP 200 |
| Pull with CA + credentials | Install, block, uninstall, verify | `signed loader accepted`, `BLOCKED`, `verdict: ok` |
| Pull with **no credentials** | Refused; nothing loaded | `bpm install: Permission denied`; `upatch list` empty |
| Pull with **wrong CA** | TLS verification fails; nothing loaded | `unable to get local issuer certificate (20)`; `upatch list` empty |

The no-credential error is the client's mapping of the proxy's HTTP 401. The
proxy log shows the 401. `[inference]`

## Commands

```bash
bash shirudo-lab e2e-registry-tls
bash shirudo-lab e2e-registry-tls --vm-name my-tls
bash shirudo-lab e2e-registry-tls --port 5055 --tls-port 5443
bash shirudo-lab e2e-registry-tls --keep-vm --keep-registry
```

Make equivalents:

```bash
make e2e-registry-tls
make e2e-registry-tls REGISTRY_TLS_PORT=5443 TLS_VM_NAME=poc-tls
```

Defaults:

| Variable | Default |
|---|---|
| `REGISTRY_PORT` | `5055` |
| `REGISTRY_TLS_PORT` | `5443` |
| `TLS_VM_NAME` | `poc-tls` |
| credentials | `lab` / `lab-only` (throwaway) |

## Evidence

| Path | Meaning |
|---|---|
| `results/registry-tls-summary.txt` | PASS, endpoint, payload, auth result |
| `results/registry-tls/no-auth.txt` | Exact no-credential refusal |
| `results/registry-tls/wrong-ca.txt` | Exact TLS trust refusal |
| `results/registry-tls/predict.txt` | TPM chain for the good load/unload |
| `results/registry-tls/verify.txt` | `verdict: ok` |
| `results/registry-tls/ev.json` | Attestation evidence |
| `results/registry-tls/proxy.log` | TLS proxy request/response log |

The TLS material and proxy log live under `results/registry-tls/`; `results/`
is gitignored.

## What this does not prove

- **Bearer/OIDC tokens, credential helpers, or mTLS.** Only Basic auth.
- **A production certificate authority or hostname policy.** The CA and server
  certificate are throwaway and valid for one day.
- **A production registry gateway.** The proxy is single-process Python in the
  lab container.
- **Signed-index subscription.** The target still installs by direct OCI tag.
- **Registry HA, rate limits, audit logs, or revocation.** None are exercised.
- **That every TLS failure mode is safe.** The test covers a wrong CA; hostname
  mismatch, expired certificate, and protocol downgrade are separate cases.

## Security notes

- Credentials are hardcoded **lab-only** values. They are not secrets and must
  not be reused.
- The proxy listens on all interfaces inside the container so the QEMU guest can
  reach it at `10.0.2.2`; it is not exposed on a public host port by this repo.
- The CA private key exists only in `results/registry-tls/` for the run and is
  not committed.
- The proxy strips the client `Authorization` header before forwarding to the
  plaintext fixture. `[repo]`

## Relationship to the other registry proofs

| Proof | Transport | Auth | Question |
|---|---|---|---|
| [`registry-e2e`](registry-e2e.md) | HTTP | none | Can a trusted package be delivered? |
| [`registry-negative`](registry-negative.md) | HTTP | none | Are bad packages/unloads refused? |
| `registry-tls` | HTTPS | Basic | Does TLS/auth work, and are failures refused? |

## Sources

- Proxy: [`scripts/registry-tls-proxy.py`](https://github.com/momokii/shirudo-poc/blob/main/scripts/registry-tls-proxy.py) `[repo]`
- E2E: [`scripts/e2e-registry-tls.sh`](https://github.com/momokii/shirudo-poc/blob/main/scripts/e2e-registry-tls.sh) `[repo]`
- Upstream registry environment variables: pinned checkout `4973f9b`, `Documentation/reference/cli/bpm.rst` `[repo]`
