# Verification

The lab ships one acceptance test: `make e2e`. It boots a fresh VM, builds and
signs an upatch, runs the CVE-2026-31431 reproducer from an unprivileged
account, unloads the shield, and verifies the TPM evidence. It exits non-zero
if any assertion fails.

## What the test runs

```mermaid
sequenceDiagram
    autonumber
    participant E as E2E script
    participant V as Guest VM
    participant T as TPM
    participant O as Operator

    E->>V: Boot fresh poc-e2e VM
    E->>V: sysctl crypto.af_alg_restrict=0
    E->>V: reproducer as nobody → SAFE
    E->>V: splice probe as nobody → SPLICE_OK
    E->>O: Build + sign upatch
    E->>V: upatch load
    V->>T: extend register (load)
    E->>V: reproducer as nobody → BLOCKED
    E->>V: splice probe as nobody → SPLICE_BLOCKED
    E->>V: upatch unload
    V->>T: extend register (unload)
    E->>V: reproducer / probe → SAFE / SPLICE_OK
    E->>V: attest --nonce ...
    E->>O: attest predict + verify
    O-->>E: verdict: ok
```

## Expected outputs

The exact strings are asserted by `scripts/e2e.sh`. Keyring IDs, register
values, nonces, and timing vary per run.

| # | Action | Assertion |
|---|---|---|
| 1 | Fresh VM | `[test-vm] VM ready` in the boot log |
| 2 | `sysctl -w crypto.af_alg_restrict=0` | `crypto.af_alg_restrict = 0` |
| 3 | `su -s /bin/sh nobody -c 'python3 repro.py'` | `SAFE` or `BROKEN` |
| 4 | `su -s /bin/sh nobody -c 'python3 splice-probe.py'` | `SPLICE_OK` |
| 5 | `shirudo-runtime upatch load …` | `signed loader accepted`, `measured` |
| 6 | reproducer as `nobody` | `BLOCKED` |
| 7 | splice probe as `nobody` | `SPLICE_BLOCKED` |
| 8 | `shirudo-runtime upatch unload …` | `measured`, `detached and unpinned` |
| 9 | reproducer as `nobody` | same state as before (`SAFE` or `BROKEN`) |
| 10 | splice probe as `nobody` | `SPLICE_OK` |
| 11 | `shirudo-runtime attest …` + `attest verify` | `eventlog: ... replay`, `verdict: ok` |

## Why two probes

- `cve-2026-31431-repro.py` drives the full reproducer. It performs the
  zero-copy splice and then checks whether the page cache was corrupted. It
  reports `BROKEN`, `SAFE`, `BLOCKED`, or `UNSUPPORTED` `[repo]`.
- `cve-2026-31431-splice-probe.py` isolates the precondition. It issues an
  ordinary copying `sendmsg` first, then a zero-copy splice. `SPLICE_BLOCKED`
  proves the copy path still works and only the splice was refused `[repo]`.

The functional tests `t3115` and `t3116` in the upstream tree use the same
signals `[repo]`.

## About `SAFE` versus `BROKEN`

`SAFE` means the reproducer reached the decrypt path and the page cache was not
corrupted. On the CI test kernel this is the observed result; it does not mean
the vulnerable primitive is absent. The `SPLICE_OK` probe result is what shows
that the vulnerable primitive was accepted before the shield.

The E2E test does not require `BROKEN`. It requires the path to be reachable
before the shield (`SAFE` or `BROKEN`) and refused after it (`BLOCKED`).

## About `crypto.af_alg_restrict`

A fresh VM may boot with `crypto.af_alg_restrict=1`, which prevents the
unprivileged reproducer from opening the AF_ALG interface. The E2E test sets it
to `0` inside the disposable guest so the `nobody` reproducer can run. This is a
test-VM setting, not a Shirudo change. Upstream functional tests run as root and
call `unrestrict()` themselves `[repo]`.

## Manual reproduction

```bash
make up
make vm VM_NAME=poc-manual
make shell VM_NAME=poc-manual
```

Inside the guest:

```bash
sysctl -w crypto.af_alg_restrict=0
su -s /bin/sh nobody -c 'python3 /workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-repro.py'
```

The upatch is built by the E2E script. For a manual run, build it first:

```bash
make e2e   # builds the upatch and copies it to the VM share
```

or build it inside the container as shown in `docs/architecture.md`.

## Attestation event count

The E2E script boots a fresh VM and performs exactly one load and one unload, so
`attest predict` is called with one `load:` and one `unload:` event. If you run
another load/unload cycle before attesting, the eventlog gains two more records.
The prediction must include **every** event since boot, or `attest verify` will
report `FAIL state: register equals the expected value` even though the TPM
evidence is valid. This exact failure was observed during a re-run; predicting
two cycles produced `verdict: ok`.

## Evidence

A passing run writes:

| Path | Contents |
|---|---|
| `results/e2e-ev.json` | TPM evidence document |
| `results/e2e-predict.txt` | `attest predict` output |
| `results/e2e-verify.txt` | Full `attest verify` output |
| `results/e2e-payload.txt` | Upatch payload SHA-256 |
| `results/e2e-summary.txt` | One-paragraph pass summary |
| `results/` | Boot and build logs, depending on the run |

The raw experiment record is in
[`lab/2026-11-25-cve-2026-31431-proof.md`](../lab/2026-11-25-cve-2026-31431-proof.md).

## What is not proven

- A production UKI, a physical TPM, or a production kernel.
- A full exploit chain, privilege escalation, or a workload-wide guarantee.
- Fleet delivery through an OCI registry or upatch tree.
- Long-running stability or performance under load.
- Correctness of the mitigation beyond the tested primitive. Shirudo proves
  provenance, not correctness `[docs]`.
