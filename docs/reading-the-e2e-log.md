# Reading the E2E log

This page is for a software engineer who is not a security specialist. It
explains what the E2E log is trying to prove, which VM each line belongs to, and
what `SAFE`, `BROKEN`, `BLOCKED`, and `SPLICE_*` mean.

The exact assertion contract is in [verification.md](verification.md); the terms
are in [glossary.md](glossary.md).

## The one-sentence version

**Before the shield, an unprivileged program can reach a vulnerable kernel
path; after the signed shield loads, that path is refused; after unload, the
path works again; the TPM records and signs the change.**

```mermaid
stateDiagram-v2
    [*] --> Before
    Before: BEFORE\npath reachable\n(SAFE or BROKEN)
    Loaded: LOADED\nsigned shield active\n(BLOCKED)
    After: UNLOADED\npath reachable again\n(same as BEFORE)
    Before --> Loaded: signed loader accepted + measured
    Loaded --> After: unload measured
```

The lab is not testing whether the exploit is "nice". It is testing a
**transition**: reachable → refused → reachable again.

## The experiment and the fix

The target is **CVE-2026-31431** `[repo]`. An `algif_aead` failed-decrypt path
writes back into source pages it does not own. The bug is reachable when foreign
page-cache pages are aliased into an AF_ALG socket by a **zero-copy splice**
(`MSG_SPLICE_PAGES`); it is not reached by an ordinary copying `sendmsg` `[repo]`.

The fix under test is a **signed BPF LSM upatch**, not a kernel patch `[repo]`:

- it attaches to the `socket_sendmsg` LSM hook;
- it refuses `MSG_SPLICE_PAGES` on an `AF_ALG` socket;
- it leaves ordinary copying AF_ALG use working.

That precision is why the probe expects `SPLICE_BLOCKED`, not `COPY_BLOCKED`.
A broad `socket_create` block would remove AF_ALG entirely and is not the
mitigation this proof loads `[repo]`.

The experiment is therefore:

1. **Before** — show the vulnerable path is reachable without the fix.
2. **Load** — apply the signed fix and measure it in the TPM.
3. **After** — show the same unprivileged attempts are refused.
4. **Unload** — show the original behavior comes back, with the unload measured.

This is a mitigation test for a running kernel; a fixed kernel update is still
the real fix.

## Lab topology and final VM count

Every proof starts with a `LAB TOPOLOGY` block and ends with `FINAL LAB STATE`.
This answers "how many VMs are there, and what remains after the run?"

| Proof | Operator | Registry | Target VMs | Final state |
|---|---|---|---|---|
| `bash shirudo-lab e2e` | Docker container | Not used (9p copy) | 1: `poc-e2e` | 1 target left running |
| `bash shirudo-lab e2e-multi` | Docker container | Not used (9p copy) | `N` fleet VMs | `N` left running by default; `0` with `--no-keep` |
| `bash shirudo-lab e2e-registry` | Docker container | OCI fixture in the same container | `N` registry VMs | Targets cleaned; registry stopped by default |

In this lab:

- **operator is not a VM**; it is the `shirudo-poc` Docker container.
- **registry is not a VM** in the registry proof; it is a Python fixture inside
  that container.
- **target VMs are the QEMU guests**.
- The application runs inside the target; it is not a separate VM.

`registry: not used` in a multi-VM final state means **that proof used 9p**,
not that the product never uses a registry. Run `e2e-registry` for the OCI
delivery proof.

The final line is authoritative for that run:

```text
FINAL LAB STATE
target VMs: 3 running (poc-fleet-canary poc-fleet-prod-1 poc-fleet-prod-2)
operator: container shirudo-poc; registry: not used
```

or, with cleanup:

```text
FINAL LAB STATE
target VMs: 0 (cleaned)
operator: container shirudo-poc; registry: not used
```

## Which VM is which

| Name | What it is |
|---|---|
| `poc-e2e` | The single-VM proof |
| `poc-fleet-canary` | First target in the multi-VM proof |
| `poc-fleet-prod-1` | Second independent target |
| `poc-fleet-prod-2` | Third independent target, when `VM_COUNT=3` |

These are **independent lab VMs**, not a Kubernetes cluster and not a real
canary traffic split. They share the same signed artifact, but each has its own
boot, kernel, vTPM, and TPM evidence. The names are labels for the proof.

Every proof line now starts with the VM name:

```text
[poc] ================ VM: poc-fleet-canary ================
[poc] [poc-fleet-canary] PHASE 1/4 - BEFORE SHIELD: ...
[poc] [poc-fleet-canary] before: SAFE - ...
```

`[test-vm]` lines are the test-VM framework booting the guest. `[poc] build:`
lines are the one-time artifact build. `[poc] [vm]` lines are the proof for that
VM.

## The four phases

| Phase | What runs | What you should see | What it means |
|---|---|---|---|
| **BEFORE** | Reproducer and splice probe as `nobody` | `SAFE` or `BROKEN`; `SPLICE_OK` | The kernel path is reachable; no shield is active |
| **LOAD** | Signed upatch load | `signed loader accepted`; `measured` | The artifact is authentic and the TPM recorded the load |
| **AFTER** | The same reproducer and probe | `BLOCKED`; `SPLICE_BLOCKED` (or `UNSUPPORTED` for the broad case) | The path is refused while the signed shield is active |
| **UNLOAD** | Signed unload | `measured`; before state; `SPLICE_OK` | The shield is removed and the original behavior is restored |

## What the words mean

These strings come from the upstream reproducer and probe `[repo]`.

| Word | What it means |
|---|---|
| `SAFE` | The reproducer reached the decrypt path, but the page cache was not modified in this run |
| `BROKEN` | The reproducer reached the path and the page cache was modified |
| `BLOCKED` | The AF_ALG socket was refused; the attack path was denied |
| `SPLICE_OK` | Both the ordinary copying `sendmsg` and the zero-copy splice were allowed |
| `SPLICE_BLOCKED` | The ordinary copy was allowed; only the zero-copy splice was refused |
| `COPY_BLOCKED` | The copy itself was refused too — too broad; not the expected result |
| `UNSUPPORTED` | The unprivileged reproducer could not open AF_ALG (often `crypto.af_alg_restrict=1`) |

### Why BEFORE can be `SAFE` or `BROKEN`

Both are accepted before the shield. They are different outcomes of the same
reachable bug:

- `SAFE`: this run did not corrupt the page cache.
- `BROKEN`: this run did corrupt it.

**`SAFE` is not a claim that the VM is not vulnerable or cannot be attacked.**
It is the reproducer's page-cache result for that run. The reachability proof is
**`SPLICE_OK`**: the zero-copy splice was accepted. A kernel can return `SAFE`
because the failed decrypt did not write back in that run, while the vulnerable
path is still present.

The E2E does not require `BROKEN`; it requires the path to be reachable before
and refused after. After unload, the state must match the before state exactly.

### Why `SPLICE_BLOCKED` is the precise result

`SPLICE_BLOCKED` means the shield did not break ordinary copying. It refused
only the zero-copy splice. `COPY_BLOCKED` would be too broad and is not accepted
by this proof.

The alternative `CASE=cve-2026-31431-broad` intentionally expects `UNSUPPORTED`
instead: its `socket_create` fix removes AF_ALG entirely, so the probe cannot
create an interface. See [Selectable cases](cases.md).

## Annotated example

A representative single-VM run:

```text
[poc] ================ VM: poc-e2e ================
[poc] [poc-e2e] target: independent VM with its own boot, kernel, vTPM, and TPM evidence
[poc] [poc-e2e] experiment: CVE-2026-31431 - the failed-decrypt write-back is reachable only when foreign page-cache pages are aliased into an AF_ALG socket by a zero-copy splice
[poc] [poc-e2e] what we try: before the shield, run the unprivileged reproducer and probe; the path should be reachable (SAFE/BROKEN and SPLICE_OK)
[poc] [poc-e2e] fix under test: signed BPF LSM upatch cve-2026-31431-alg-splice-block refuses AF_ALG MSG_SPLICE_PAGES; ordinary copying sendmsg stays allowed
[poc] [poc-e2e] success: with the shield loaded the same attack is BLOCKED; after unload the before state returns; the TPM measures both changes
[poc] [poc-e2e] PHASE 1/4 - BEFORE SHIELD: establish that the vulnerable kernel path is reachable without the fix
[poc] ok: [poc-e2e] setup: unprivileged AF_ALG is enabled for this demo
[poc] [poc-e2e] before: SAFE - the path was reachable; this run did not modify the page cache
[poc] [poc-e2e] note: SAFE is the reproducer's page-cache result, not a claim that the VM is not vulnerable; SPLICE_OK below proves the path is reachable
[poc] ok: [poc-e2e] before: SPLICE_OK means the zero-copy splice is allowed
[poc] [poc-e2e] PHASE 2/4 - LOAD: apply the signed fix and record it in the TPM
[poc] ok: [poc-e2e] load: signed loader accepted
[poc] ok: [poc-e2e] load: the load was measured into the TPM
[poc] [poc-e2e] PHASE 3/4 - AFTER LOAD: the same unprivileged attempts must be refused by the fix
[poc] ok: [poc-e2e] after: BLOCKED means the AF_ALG path was refused
[poc] ok: [poc-e2e] after: SPLICE_BLOCKED means sendmsg works but the splice is refused
[poc] [poc-e2e] PHASE 4/4 - UNLOAD: remove the fix and prove the original state returns
[poc] ok: [poc-e2e] unload: the unload was measured into the TPM
[poc] [poc-e2e] unload: SAFE - matches the before state (SAFE); no residual difference
[poc] ok: [poc-e2e] unload: SPLICE_OK means the path is open again
[poc] [poc-e2e] TPM: collecting evidence and verifying it offline
[poc] ok: [poc-e2e] TPM: verdict ok
[poc] [poc-e2e] RESULT: before=SAFE | loaded=BLOCKED | unloaded=SAFE | tpm=ok
[poc] ================ VM: poc-e2e proof PASS ================
```

The summary repeats the transition in one line:

```text
result: before=SAFE -> loaded=BLOCKED -> unloaded=SAFE -> tpm=ok
meaning: before=path reachable; loaded=attack denied; unloaded=path restored
```

For a multi-VM run, each VM gets its own banner and its own summary line:

```text
vm: poc-fleet-canary result: before=SAFE -> loaded=BLOCKED -> unloaded=SAFE -> tpm=ok
vm: poc-fleet-prod-1 result: before=SAFE -> loaded=BLOCKED -> unloaded=SAFE -> tpm=ok
```

## Multi-VM E2E has a top-level banner

The multi-VM run starts with `MULTI-VM E2E: one signed upatch on independent
targets`, then explains what success looks like before the boot logs. Each
target then gets its own `================ VM: <name> ================` banner.

## Registry E2E has its own banners

The registry proof adds `REGISTRY E2E`, `STEP 1/4` to `STEP 4/4`, and
`REGISTRY TARGET: <vm>` banners. The target's one-line `RESULT` uses the same
`SAFE/BROKEN -> BLOCKED -> restored -> tpm` idea. See
[Local OCI registry E2E](registry-e2e.md).

## What this does not show

- It is one CVE primitive on a disposable VM, not a full exploit chain.
- It is not a production UKI, physical TPM, or traffic split. The separate
  `bash shirudo-lab e2e-registry` proof adds a direct OCI tag install;
  `bash shirudo-lab e2e-registry-index` adds one-target signed-index delivery. Fleet-scale
  subscription and production registry security are not covered. TLS/Basic auth
  has its own `e2e-registry-tls` proof.
- It proves the path is blocked and the TPM measured the loaded set; it does not
  prove the application is correct or that the mitigation is free of
  side effects.
- The test-only `crypto.af_alg_restrict=0` is not a production setting.

## Related

- [Verification](verification.md) — exact assertions and manual commands
- [Multi-VM E2E lab](multi-vm-poc.md) — independent targets and TPM evidence
- [Memory policy](memory-policy.md) — why `htop` is smaller than `-m 4G`
- [Glossary](glossary.md) — `SAFE`, `BLOCKED`, TPM, and other terms
