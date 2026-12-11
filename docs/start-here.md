# Start here: a guided tour for software engineers

This page is for a software engineer who knows Linux and Docker but does **not**
work in cybersecurity. You do not need to know eBPF, LSM, TPM, PCR, or OCI
before starting.

By the end of the short path you should be able to answer:

- What is this repository for?
- What are the operator, target, and registry roles?
- What exactly does `make e2e` prove?
- How do I read the log and the evidence?
- What should I **not** conclude from a PASS?

The deeper reference pages are linked at the end.

## 1. What this repository is

This is a **lab/PoC**, not a production deployment guide.

It boots disposable Linux VMs, loads a signed kernel-level program (an
**upatch**), shows a vulnerable path being blocked, unloads it, and verifies TPM
evidence. The same lab also has a local OCI registry proof.

The purpose is to make the mechanism observable:

```text
operator builds and signs
        ↓
target receives/pulls
        ↓
kernel enforces
        ↓
TPM records
        ↓
operator/verifier checks evidence
```

Read [Purpose and non-goals](../README.md#purpose-and-non-goals) for the full
scope.

## 2. The mental model

| Role | In this lab | What it does |
|---|---|---|
| **Operator** | Docker container `shirudo-poc` | Builds, signs, publishes, verifies. **Not a target VM.** |
| **Registry** | Optional local OCI fixture in the same container | Stores a signed package/index for the registry proof. **Not a target VM.** |
| **Target** | QEMU VM (`poc-e2e` or `poc-fleet-*`) | Has its own kernel, TPM, boot, and target package. Runs the workload. |
| **Application** | Reproducer/probe inside the target | Not a separate VM and not Shirudo itself. |

The target is **agentless**: no daemon listens for commands. It runs one-shot
commands and timers `[docs]`.

A short security background:

- **BPF/eBPF** lets the kernel run small verified programs at hooks without a
  reboot `[docs]`.
- **TPM** records measurements and signs evidence; it does not prove the
  application is correct `[docs]`.
- **TPM evidence** is checked by the operator/verifier offline, with a nonce and
  pinned expectations `[docs]`.

If those three sentences are enough, continue. Otherwise read
[Concepts](concepts.md) first.

## 3. Before you start

You need:

- Linux x86-64, Docker access, and a writable `/dev/kvm`
- About 20 GB free disk
- 8 GB free RAM for one VM; 10 GB for two; 14 GB for three `[inference]`
- Network access for the first bootstrap/image build

Run:

```bash
cd /path/to/shirudo/poc
bash shirudo-lab doctor
```

`doctor` checks Docker, KVM, required commands, disk, memory, and git. If it
fails, fix that before running a proof.

## 4. The shortest successful path

Not sure this is the path you want? Use
[Choose your path](choose-your-path.md) to pick by question instead of by
command count.

```bash
bash shirudo-lab bootstrap   # clone the pinned upstream checkout
bash shirudo-lab image       # build the lab image (first time: 10–20 minutes)
bash shirudo-lab up          # start the container
bash shirudo-lab e2e         # boot one VM and run the proof
```

If the image already exists, `bootstrap`/`image` can be skipped.

At the end you should see:

```text
Shirudo PoC E2E: PASS
result: before=SAFE -> loaded=BLOCKED (probe=SPLICE_BLOCKED) -> unloaded=SAFE -> tpm=ok
```

That is the whole default proof in one line.

## 5. What the four phases mean

The log is intentionally split into phases:

| Phase | What happens | What you should see | Plain meaning |
|---|---|---|---|
| **BEFORE** | Run the reproducer as `nobody` | `SAFE` or `BROKEN`; `SPLICE_OK` | The vulnerable path is reachable; no shield |
| **LOAD** | Load the signed upatch | `signed loader accepted`; `measured` | The artifact is authentic; TPM recorded the load |
| **AFTER** | Run the same attempts | `BLOCKED`; `SPLICE_BLOCKED` | The path is refused while the shield is active |
| **UNLOAD** | Remove the shield | `measured`; before state; `SPLICE_OK` | The original behavior returns |
| **TPM** | Quote/evidence | `verdict: ok` | The verifier accepted the measured state |

Important:

- `SAFE` is **not** “the VM is secure”. It means this run reached the path but
  did not corrupt the page cache. `SPLICE_OK` is the reachability proof.
- `BLOCKED` only appears **after** the signed shield is loaded.
- `verdict: ok` is not a proof that the mitigation is correct; it proves the
  TPM-signed state matched the verifier's expectations.

The line-by-line version is [Reading the E2E log](reading-the-e2e-log.md).

## 6. Read the evidence

```bash
cat results/e2e-summary.txt
cat results/e2e-verify.txt
```

The summary is for humans. The verify file is the detailed offline check:
nonce, AK, quote, register, eventlog replay, state.

For the multi-VM proof:

```bash
cat results/multi-summary.txt
ls results/multi/
```

For the registry proof:

```bash
cat results/registry-summary.txt
ls results/registry/
```

For the negative proof:

```bash
cat results/registry-negative-summary.txt
cat results/registry-negative/wrong-unload.txt
```

For TLS/auth:

```bash
cat results/registry-tls-summary.txt
cat results/registry-tls/no-auth.txt
```

For signed-index delivery:

```bash
cat results/registry-index-summary.txt
cat results/registry-index/verify.txt
```

## 7. What you just proved — and did not prove

You proved, on a disposable test target:

- a signed upatch can load;
- the kernel can refuse the tested path;
- unload restores the tested state;
- TPM evidence verifies.

You did **not** prove:

- the kernel is patched;
- every attack variant is blocked;
- your application is secure;
- the mitigation is correct for all workloads;
- production UKI/Secure Boot, physical TPM, or fleet scale.

The full expectation boundary is [What Shirudo can and cannot protect](expectations.md).

## 8. Optional advanced proofs

The core path ended at section 7. Everything below is optional. Pick one
question at a time; you do not need to run them all.

[Choose your path](choose-your-path.md) gives the same material by intent.

### Multiple independent VMs

```bash
bash shirudo-lab e2e-multi --count 3 --no-keep
```

This copies the same artifact over 9p to independent targets. It does **not**
use the registry; that is a separate proof.

### OCI registry delivery

```bash
bash shirudo-lab e2e-registry --targets 2
```

This builds a package, pushes it to a local OCI fixture, and each target
installs it through `bpm install`. This proof uses a **direct tag**; the
signed-index path below is a separate proof.

The negative proof is the fail-closed counterpart:

```bash
bash shirudo-lab e2e-registry-negative
```

It checks that a rogue signer, a tampered package, and a wrong unload are
refused, that nothing is loaded after the refusals, and that the good package
still works. Read the exact cases in [Registry negative tests](registry-negative.md).

For HTTPS and Basic auth:

```bash
bash shirudo-lab e2e-registry-tls
```

It proves the good pull and refuses no credentials and a wrong CA. Read
[Registry TLS and Basic auth](registry-tls.md).

### Signed-index delivery

```bash
bash shirudo-lab e2e-registry-index
```

This is the advanced delivery path:

- a signed config image gives the target a repository definition;
- the target verifies the signed index;
- `bpm install <source>/<package>` installs by repository name;
- the repository timer/service upgrades `1.0.0` to `1.1.0`;
- a tampered index is refused while the loaded shield stays active.

Read [Signed index, explained](signed-index.md) first, then
[Signed-index delivery E2E](registry-index.md).

### Other cases

```bash
bash shirudo-lab cases
bash shirudo-lab case-info --case cve-2026-31431-broad
bash shirudo-lab e2e --case cve-2026-31431-broad
```

### Deeper concepts

- [Concepts: eBPF, LSM, TPM, boot](concepts.md)
- [Glossary](glossary.md)
- [How Shirudo works end to end](end-to-end-process.md)
- [Using Shirudo in a real deployment](using-shirudo.md)
- [Post-quantum signing keys](post-quantum-keys.md)

## 9. If something goes wrong

| Symptom | Start here |
|---|---|
| `doctor` fails | Docker daemon, `/dev/kvm`, disk, or missing command |
| VM name has state | [Troubleshooting](troubleshooting.md) and `bash shirudo-lab vm-list` |
| Registry not ready | `bash shirudo-lab registry-down`, then `registry-up` |
| Memory preflight refuses | stop unused VMs or use `--no-keep` |
| Attestation fails | check `results/*-verify.txt`; do not “fix” by weakening expectations |

Do not use `--force` or `clean --confirm` unless you intend to destroy local
state.

## 10. Documentation map

| If you want to… | Read |
|---|---|
| Understand the purpose | README `Purpose and non-goals` |
| Understand eBPF/TPM/boot | [Concepts](concepts.md) |
| Read the proof output | [Reading the E2E log](reading-the-e2e-log.md) |
| See the exact assertions | [Verification](verification.md) |
| Know the limits | [Expectations](expectations.md), [Use cases and boundaries](use-cases-and-security-boundaries.md) |
| Run multiple targets | [Multi-VM E2E](multi-vm-poc.md) |
| Test OCI delivery | [Local OCI registry E2E](registry-e2e.md) |
| Test refusal paths | [Registry negative tests](registry-negative.md) |
| Test HTTPS/auth | [Registry TLS and Basic auth](registry-tls.md) |
| Test automatic repository delivery | [Signed index, explained](signed-index.md), [Signed-index delivery E2E](registry-index.md) |
| Use one CLI | [CLI reference](cli.md) |
| Rotate signing keys | [Post-quantum keys](post-quantum-keys.md) |
| Fix an error | [Troubleshooting](troubleshooting.md) |

## 11. Sources

- [Who is Shirudo for](https://docs.shirudo.dev/start/who-is-shirudo-for.html)
- [Security model](https://docs.shirudo.dev/security/security-model.html)
- [System requirements](https://docs.shirudo.dev/operate/plan/system-requirements.html)
- [Deployment checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html)
- Local [Verification](verification.md), [Reading the E2E log](reading-the-e2e-log.md),
  [Expectations](expectations.md), and [Concepts](concepts.md)
