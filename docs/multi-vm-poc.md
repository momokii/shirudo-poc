# Multi-VM E2E lab

The single-VM proof answers "does the shield work on a target?" The multi-VM
proof answers a different question: **does the same signed artifact work on
several independent targets, and does each target produce its own valid TPM
evidence?**

This is still a lab. It copies the artifact to each VM over a 9p share; it does
not use an OCI registry or a production rollout. The separate
[Local OCI registry E2E](registry-e2e.md) covers a direct OCI tag install from
the lab registry fixture.

## Topology

```mermaid
flowchart LR
    O["Operator host\nbuild + sign once"] --> U["results/upatch/\n.upatch + .unload"]
    U --> C["VM: poc-fleet-canary\nkernel + vTPM + disk"]
    U --> P1["VM: poc-fleet-prod-1\nkernel + vTPM + disk"]
    U -.->|"VM_COUNT=3+"| P2["VM: poc-fleet-prod-2\nkernel + vTPM + disk"]
    C --> EC["results/multi/\npoc-fleet-canary-*.json"]
    P1 --> EP["results/multi/\npoc-fleet-prod-1-*.json"]
    P2 -.-> EP2["results/multi/\npoc-fleet-prod-2-*.json"]
```

Each VM has its own QEMU process, disk, vTPM state, boot, kernel, and
`shirudo init` instance `[repo]`. The artifact is built and signed **once**; the
proof is run **per VM**; each VM's TPM evidence is verified separately `[repo]`.
Production gives every target its own TPM state; a cloned vTPM must receive
fresh state, never a copy of another target's TPM `[docs]`.

## Run it

```bash
# Default: two VMs (canary + one production target)
bash shirudo-lab e2e-multi

# Three VMs
bash shirudo-lab e2e-multi --count 3

# Explicit names
bash shirudo-lab e2e-multi --names "poc-fleet-canary poc-fleet-prod-1 poc-fleet-prod-2"

# Free the VMs after the proof; evidence stays in results/
bash shirudo-lab e2e-multi --no-keep

# Choose another full-E2E case
bash shirudo-lab e2e-multi --case cve-2026-31431-broad --count 2
```

`htop` can show much less than 4 GB per VM because QEMU allocates host pages
lazily; the guest cap is not the resident set. That is expected. See
[Memory policy](memory-policy.md), and use `bash shirudo-lab mem-report` to
inspect the configured cap, guest use, and QEMU RSS.

If the preflight refuses, it is protecting the run: a previous 3-VM attempt
under memory pressure lost a VM and left a stale PASS summary. The current
harness clears old summary/evidence before any work, so a refused or failed run
cannot display an earlier success.

With the default names, the target uses its own fleet names and does not touch
`poc`, `quickstart`, or `poc-e2e`. It resets any VM whose name it is about to
reuse, including a hand-created VM that happens to use a fleet name.

Resource use `[inference]`: each test VM is configured with 4 vCPUs and 4 GB.
The harness reserves **4 GB per VM plus a 2 GB host reserve**: 10 GB for two VMs,
14 GB for three. The 4 GB matches the configured guest cap; the reserve covers
QEMU overhead. Stop unused lab VMs first:

```bash
docker exec -e VM_NAME=poc-e2e shirudo-poc bash -lc \
  'cd /workspace/shirudo && make -C testing vm-stop'
```

## Topology and final VM count

The multi-VM log starts with `LAB TOPOLOGY`:

```text
operator: Docker container shirudo-poc (not a target VM)
registry: not used; artifact copied over 9p
target VMs: 3 (poc-fleet-canary poc-fleet-prod-1 poc-fleet-prod-2)
target agent: none; one-shot commands/timers
VM count at end: 3 running (or 0 with --no-keep)
```

At the end it prints `FINAL LAB STATE`. `registry: not used` means **this
proof** delivers over the 9p share; it is not a claim that Shirudo does not use
a registry. OCI delivery is a separate proof:

```bash
bash shirudo-lab e2e-registry --targets 3
```

The operator and registry are not extra VMs in this lab; they are the container
and a 9p share for the multi-VM proof. Only the `poc-fleet-*` names are QEMU
targets.

## What it proves

For **each** VM, in order:

1. The VM boots fresh with its own vTPM.
2. `crypto.af_alg_restrict=0` is set for the demo. This is a **test-only**
   weakening; never disable that restriction in production `[inference]`.
3. The unprivileged reproducer is `SAFE` or `BROKEN` before the shield.
4. The splice probe returns `SPLICE_OK`.
5. The signed loader is accepted and the load is measured.
6. The reproducer returns `BLOCKED`.
7. The splice probe returns `SPLICE_BLOCKED`.
8. The signed unload is measured.
9. The reproducer returns to its pre-load state.
10. The splice probe returns `SPLICE_OK`.
11. `shirudo attest` produces evidence; the operator predicts the two events and
    verifies the evidence offline with `verdict: ok`.

The assertions are the same functions used by `make e2e`
(`scripts/proof.sh`), so the single-VM and multi-VM paths cannot drift apart
without both failing.

## Evidence

| File | Meaning |
|---|---|
| `results/multi-summary.txt` | Overall PASS, date, upstream, VM count, payload |
| `results/upatch/*.upatch` | The one signed load and unload artifact |
| `results/upatch/payload.txt` | Payload SHA-256 |
| `results/multi/<vm>-ev.json` | TPM evidence from that VM |
| `results/multi/<vm>-predict.txt` | Expected event chain |
| `results/multi/<vm>-verify.txt` | Offline verification (`verdict: ok`) |

Check that the VMs produced distinct TPM identities `[inference]`:

```bash
jq -r .ak.name results/multi/*-ev.json | sort | uniq -c
```

Each VM should have its own AK name `[inference]`. The payload digest should be
identical across all VMs, because they loaded the same signed artifact
`[inference]`:

```bash
grep -H 'verdict: ok' results/multi/*-verify.txt
cat results/upatch/payload.txt
```

## Inspect a running fleet VM

```bash
make vm-list
make shell VM_NAME=poc-fleet-canary
make shell VM_NAME=poc-fleet-prod-1
```

Inside the VM, `shirudo-runtime upatch get` shows what the kernel holds. The
guest's `/mnt/shirudo-out` is the shared result directory for that VM.

## What it does not prove

- **No registry path in this multi-VM script.** It copies the `.upatch` file; it
  does not run `bpm push`, `bpm repo update`, `bpm install`, or an OCI pull.
  The separate [registry E2E](registry-e2e.md) covers a direct OCI tag install;
  [signed-index delivery](registry-index.md) covers one-target repository
  subscription. Multi-target subscription and rollout are still outside both
  proofs `[inference]`.
- **No independent operators.** All VMs trust the same test key and the same
  build. This does not test key rotation or per-team keys `[inference]`.
- **No real canary routing.** `poc-fleet-canary` is a name, not a traffic
  splitter. There is no load balancer or progressive rollout `[inference]`.
- **No production boot chain.** The VMs use the test kernel and a vTPM, not a
  physical TPM, a vendor UKI, or a production Secure Boot chain `[inference]`.
- **No fleet scale.** Two or three VMs show that the proof is per-target; they
  do not model thousands of targets, registry rate limits, or a control plane
  `[inference]`.
- **No multi-architecture run.** The lab kernel is x86-64; a riscv64 target has
  not been booted here `[repo]`.
- **No authorisation proof for the application.** The TPM proves the loaded set
  and boot measurements, not that the application behaved correctly `[docs]`.

## Next steps for a richer fleet proof

Some delivery depth now exists, but these are still planned, not implemented
`[inference]`:

1. Give the canary and production VMs different config images or package sets,
   then show that each target's evidence matches its own expected state.
2. Add a negative case: a VM with a stale/unloaded state must fail verification.
3. Run the signed-index path on multiple targets, not just one.
4. Add a second architecture or a second kernel build.
5. Automate the summary as a CI job on a self-hosted KVM runner.

## Official background

The lab follows these product rules:

- Every target has its own TPM and evidence; the operator keeps no fleet state
  and has no push channel
  ([Scalability](https://docs.shirudo.dev/operate/plan/scalability.html)).
- A target is provisioned and tested against the deployment checklist
  ([Deployment checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html)).
- Evidence is verified offline with the expected AK, PCR binding, and state
  ([Attest](https://docs.shirudo.dev/operate/run/attest.html)).
- The target platform requirements include TPM 2.0 and the bpf-next kernel
  ([System requirements](https://docs.shirudo.dev/operate/plan/system-requirements.html)).

The multi-VM harness itself is a lab tool, not a Shirudo command `[inference]`.
It deliberately uses a direct file copy instead of an OCI registry; the
production delivery path is outside this proof `[inference]`.

## Reading the output

Each VM gets a banner and every proof line is prefixed with its name. The summary
uses one line per VM:

```text
vm: poc-fleet-canary result: before=SAFE -> loaded=BLOCKED -> unloaded=SAFE -> tpm=ok
```

For the meaning of `SAFE`, `BROKEN`, `BLOCKED`, and `SPLICE_*`, and which VM owns
which line, read [Reading the E2E log](reading-the-e2e-log.md).

## Related

- [Verification](verification.md) — the single-VM contract and manual checks
- [Setup and scaling](setup-and-scaling.md) — the production multi-target patterns
- [Environments](environments.md) — where a target can run
- [Concepts](concepts.md) — BPF, TPM, and the boot chain
- [Use cases and security boundaries](use-cases-and-security-boundaries.md) — what
  the proof does and does not establish
