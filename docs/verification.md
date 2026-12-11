# Verification

> If you are new, read [Start here](start-here.md) first, then
> [Shirudo explained simply](explained-simply.md).
> The [glossary](glossary.md) defines every output word. For a line-by-line
> explanation of the log, including which VM owns each line, read
> [Reading the E2E log](reading-the-e2e-log.md). This page is the exact test
> contract.

The lab's default acceptance test is `bash shirudo-lab e2e`. It boots a fresh VM, builds and
signs an upatch, runs the selected reproducer from an unprivileged account,
unloads the shield, and verifies the TPM evidence. It exits non-zero if any
assertion fails.

The default is `CASE=cve-2026-31431`. See [Selectable CVE/vuln cases](cases.md)
for the precise and broad AF_ALG cases and for the catalog-only detectors/Java
demos that are not presented as full proofs.

## What you are watching

The test answers four questions: can the attack path be reached before the
shield, does the signed shield load, is the path refused after it loads, and can
the operator verify the TPM record afterwards? The output words (`SAFE`,
`BLOCKED`, `measured`, `verdict: ok`, and so on) are explained in the
[glossary](glossary.md).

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

The shortest reproducible path is the automated E2E:

```bash
bash shirudo-lab e2e
```

It builds the upatch, copies it to the VM share, runs the full sequence, and
leaves the `poc-e2e` VM running with the artifacts in `/mnt/shirudo-out`. Use it
for a manual walkthrough:

```bash
bash shirudo-lab shell --vm-name poc-e2e
```

Inside the guest, as root:

```bash
sysctl -w crypto.af_alg_restrict=0
```

Run the reproducer and probe as the unprivileged `nobody` account:

```bash
su -s /bin/sh nobody -c 'python3 /workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-repro.py'
# SAFE   (or BROKEN on a vulnerable kernel)

su -s /bin/sh nobody -c 'python3 /workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-splice-probe.py'
# SPLICE_OK
```

Load the signed shield:

```bash
shirudo-runtime upatch load /mnt/shirudo-out/cve-2026-31431-alg-splice-block.upatch
# upatch load: signed loader accepted ...
# upatch load: ... measured ...
```

Repeat the same two commands. They must now print:

```text
BLOCKED
SPLICE_BLOCKED
```

Unload and repeat again:

```bash
shirudo-runtime upatch unload /mnt/shirudo-out/cve-2026-31431-alg-splice-block.unload.upatch
su -s /bin/sh nobody -c 'python3 /workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-repro.py'
su -s /bin/sh nobody -c 'python3 /workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-splice-probe.py'
```

Expected:

```text
SAFE
SPLICE_OK
```

### `UNSUPPORTED` instead of `SAFE`

A fresh VM boots with `crypto.af_alg_restrict=1`. The unprivileged reproducer
cannot change that sysctl, so it reports `UNSUPPORTED` instead of reaching the
AF_ALG interface. Run the `sysctl -w crypto.af_alg_restrict=0` line as root first.
This is a test-VM setting, not a Shirudo change.

### `SAFE` instead of `BLOCKED`

`BLOCKED` only happens while the shield is loaded. Before the load, `SAFE` is
correct: the reproducer reached the path and the page cache was not corrupted.
Load the upatch, then run the reproducer again.

### Using a custom VM

The E2E artifacts are prepared for `poc-e2e`. To use another VM, copy the built
artifacts into that VM's share before loading:

```bash
docker exec shirudo-poc cp \
  /workspace/shirudo/build/tutorial/cve-2026-31431-alg-splice-block.upatch \
  /workspace/shirudo/build/tutorial/cve-2026-31431-alg-splice-block.unload.upatch \
  /workspace/shirudo/build/test-vm/vms/<vm-name>/result/
```

Then use `make shell VM_NAME=<vm-name>` and the same guest commands.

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

## Multi-VM proof

The single-VM run above proves one target. The multi-VM run proves the same
signed artifact on several independent targets and verifies each target's own
TPM evidence:

```bash
bash shirudo-lab e2e-multi                 # two VMs
bash shirudo-lab e2e-multi --count 3       # three VMs
bash shirudo-lab e2e-multi --no-keep       # free the VMs after the run
```

A passing run writes:

| Path | Contents |
|---|---|
| `results/multi-summary.txt` | Overall pass, date, upstream, VM count, payload |
| `results/upatch/*.upatch` | The one signed load + unload artifact |
| `results/multi/<vm>-ev.json` | TPM evidence from that VM |
| `results/multi/<vm>-predict.txt` | Expected event chain |
| `results/multi/<vm>-verify.txt` | Offline verification (`verdict: ok`) |

Check the TPM identities are distinct and every verdict passes:

```bash
jq -r .ak.name results/multi/*-ev.json | sort | uniq -c
grep -H 'verdict: ok' results/multi/*-verify.txt
```

The multi-VM run still copies the `.upatch` file over a 9p share. The separate
The `bash shirudo-lab e2e-registry` proof covers a direct OCI tag install from
the local registry fixture; it does **not** cover signed-index subscription, a
canary traffic splitter, a physical TPM, a production UKI, or fleet scale.
`bash shirudo-lab e2e-registry-index` covers one-target signed-index delivery
separately. TLS/auth has its own `bash shirudo-lab e2e-registry-tls` proof.
See [Multi-VM E2E lab](multi-vm-poc.md) and
[Local OCI registry E2E](registry-e2e.md).

Official background for the lab's assumptions:
[Scalability](https://docs.shirudo.dev/operate/plan/scalability.html) (one
operator, many targets, no fleet state), [Attest](https://docs.shirudo.dev/operate/run/attest.html)
(offline evidence verification), and the
[deployment checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html).

## Registry E2E

The default proof copies the artifact over a 9p share. The registry proof adds
the OCI delivery path:

```bash
bash shirudo-lab e2e-registry --targets 2   # two targets
bash shirudo-lab e2e-registry --targets 1
```

It builds a signed `.bee`, pushes the package and signed index to a local OCI
fixture, has each target `bpm install` it, checks block/uninstall, and verifies
TPM evidence. The target uses a direct OCI tag install; signed-index
subscription is not exercised by this proof. See
[Local OCI registry E2E](registry-e2e.md). The separate
`bash shirudo-lab e2e-registry-index` proof covers signed-index delivery.

## Registry negative E2E

`bash shirudo-lab e2e-registry-negative` proves the other half: an untrusted signer, a
tampered package, and a wrong-payload unload are refused; no refused artifact
is loaded; the shield remains active after the wrong unload; and the good
package still installs and verifies. See
[Registry negative tests](registry-negative.md).

## Registry TLS/auth E2E

`bash shirudo-lab e2e-registry-tls` puts a local TLS + Basic-auth terminator in front of
the HTTP fixture. It pushes and pulls a trusted package over HTTPS with
credentials, refuses a pull with no credentials and a pull with the wrong CA,
and then proves the good install/block/uninstall and TPM verification. See
[Registry TLS and Basic auth](registry-tls.md).

## Signed-index delivery E2E

`bash shirudo-lab e2e-registry-index` adds the repository layer:

- a signed config image supplies the repository definition and certificate;
- `bpm repo update` verifies the signed index;
- `bpm install <source>/<package>` installs by repository name;
- the repository timer/service upgrades `1.0.0` to `1.1.0`;
- a corrupted index is refused and the installed shield stays loaded;
- uninstall restores the before state and TPM evidence verifies.

See [Signed-index delivery E2E](registry-index.md). This proof does not add TLS
or auth; those remain in the separate TLS proof.

For the plain-language expectation boundary behind these limits, read
[What Shirudo can and cannot protect](expectations.md).

## What is not proven

- A production UKI, a physical TPM, or a production kernel.
- A full exploit chain, privilege escalation, or a workload-wide guarantee.
- Upatch-tree delivery and a production OCI registry. Signed-index delivery is
  covered by `bash shirudo-lab e2e-registry-index`; a direct OCI tag install is
  covered by `bash shirudo-lab e2e-registry`. The index proof starts the
  repository service directly
  after checking the timer is active; it does not wait a full timer interval.
- Long-running stability or performance under load.
- Correctness of the mitigation beyond the tested primitive. Shirudo proves
  provenance, not correctness `[docs]`.
