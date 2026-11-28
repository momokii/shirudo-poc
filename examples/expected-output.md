# Expected output

The exact keyring ID, register value, nonce, and timing vary per run. The
strings below are the ones `scripts/e2e.sh` asserts. A real run prints more
lines from the VM build and `attest verify`.

## `make e2e`

```text
[poc] resetting E2E VM poc-e2e
...
[test-vm] VM ready: name=poc-e2e ...
[poc] VM poc-e2e is ready
[poc] building and signing the CVE upatch
wrote build/tutorial/cve-2026-31431-alg-splice-block.upatch ...
wrote build/tutorial/cve-2026-31431-alg-splice-block.unload.upatch ...
[poc] ok: unprivileged AF_ALG is enabled
SAFE
[poc] ok: reproducer reaches the path before load
SPLICE_OK
[poc] ok: splice is allowed before load
upatch load: signed loader accepted, keyring ...
upatch load: ... measured, register ...
[poc] ok: signed loader accepted
[poc] ok: load is measured into the TPM
BLOCKED
[poc] ok: reproducer is blocked after load
SPLICE_BLOCKED
[poc] ok: zero-copy splice is blocked after load
upatch unload: ... measured, register ...
upatch unload: ... detached and unpinned
[poc] ok: unload is measured into the TPM
SAFE
[poc] ok: reproducer reaches the path after unload
SPLICE_OK
[poc] ok: splice is allowed after unload
...
OK    eventlog: 3 records replay to the certified value
OK    state: register equals the expected value
NOTE  event after boot: upatch_load cve-2026-31431-alg-splice-block
NOTE  event after boot: upatch_unload cve-2026-31431-alg-splice-block
verdict: ok
[poc] ok: TPM attestation verdict
Shirudo PoC E2E: PASS
date: ...
vm: poc-e2e
upstream: 4973f9b
payload: 8be0...
attestation: verdict ok
```

## What the output means

| Output | Meaning |
|---|---|
| `SAFE` | The reproducer reached the decrypt path and the page cache was not corrupted. The `SPLICE_OK` line is the proof that the vulnerable primitive was accepted. |
| `BLOCKED` | The shield refused the AF_ALG/splice path. |
| `signed loader accepted` | The kernel verified the signed loader against the sealed `.bpf` keyring. |
| `measured` | The load or unload extended the TPM register and appended an eventlog record. |
| `verdict: ok` | The operator's offline verification passed: nonce, attestation key, quote, register, eventlog replay, and state. |

## `make vm-list`

```text
poc-e2e                  running
quickstart2              running
quickstart               stopped
```

Use the running name for `make shell`:

```bash
make shell VM_NAME=quickstart2
```

## `make lint`

```text
lint: PASS
```

If `shellcheck` is installed, `make lint` also runs it. The repository checks
verify that all documented files exist, that scripts parse, and that no obvious
secret pattern is present.
