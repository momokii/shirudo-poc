# Expected output

The exact keyring ID, register value, nonce, and timing vary per run. The
strings below are the ones the scripts assert. A real run prints more lines from
the VM build and `attest verify`.

The default case is `cve-2026-31431`; see [Selectable cases](../docs/cases.md)
and [Reading the E2E log](../docs/reading-the-e2e-log.md).

## `make cases`

```text
id                           cve                kind           status        upatch
cve-2026-31431               CVE-2026-31431     mitigation     full-e2e      cve-2026-31431-alg-splice-block
cve-2026-31431-broad         CVE-2026-31431     mitigation     full-e2e      cve-2026-31431-af-alg-block
cve-2025-71093               CVE-2025-71093     detector       catalog-only  cve-2025-71093-e1000-tbi-detector
...
```

`make case-info CASE=cve-2026-31431-broad` prints one row with its notes.

## `make e2e`

Before the first proof line, `bash shirudo-lab e2e` prints a short orientation
banner:

```text
== CORE E2E: signed shield blocks one CVE path ==
What happens: one VM; the attack path is reachable -> a signed upatch loads
              -> the same attack is blocked -> the shield unloads
              -> the operator verifies TPM evidence.
Expected:     before=SAFE or BROKEN; loaded=BLOCKED; unloaded=before; tpm=ok.
Not proved:   production boot/fleet, other attack variants, or shield correctness.
Docs:         docs/start-here.md, docs/reading-the-e2e-log.md
```

The proof log then starts with its own section banner:

```text
[poc] case: cve-2026-31431 (CVE-2026-31431, mitigation, full-e2e)
[poc] experiment: CVE-2026-31431 - the failed-decrypt write-back is reachable only when foreign page-cache pages are aliased into an AF_ALG socket by a zero-copy splice
[poc] fix under test: precise signed BPF LSM upatch cve-2026-31431-alg-splice-block refuses AF_ALG MSG_SPLICE_PAGES; ordinary copying sendmsg stays allowed

[poc] ================ VM: poc-e2e ================
[poc] [poc-e2e] PHASE 1/4 - BEFORE SHIELD: establish that the vulnerable kernel path is reachable without the fix
[poc] [poc-e2e] before: SAFE - the path was reachable; this run did not modify the page cache
[poc] [poc-e2e] note: SAFE is the reproducer's page-cache result, not a claim that the VM is not vulnerable; SPLICE_OK below proves the path is reachable
[poc] ok: [poc-e2e] before: SPLICE_OK means the zero-copy splice is allowed

[poc] [poc-e2e] PHASE 2/4 - LOAD: apply the signed fix and record it in the TPM
[poc] ok: [poc-e2e] load: signed loader accepted
[poc] ok: [poc-e2e] load: the load was measured into the TPM

[poc] [poc-e2e] PHASE 3/4 - AFTER LOAD: the same unprivileged attempts must be refused by the fix
[poc] ok: [poc-e2e] after: BLOCKED means the AF_ALG path was refused
[poc] ok: [poc-e2e] after: expected SPLICE_BLOCKED from the case probe

[poc] [poc-e2e] PHASE 4/4 - UNLOAD: remove the fix and prove the original state returns
[poc] ok: [poc-e2e] unload: the unload was measured into the TPM
[poc] [poc-e2e] unload: SAFE - matches the before state (SAFE); no residual difference
[poc] ok: [poc-e2e] unload: SPLICE_OK means the path is open again

[poc] [poc-e2e] TPM: collecting evidence and verifying it offline
[poc] ok: [poc-e2e] TPM: verdict ok
[poc] [poc-e2e] RESULT: before=SAFE | loaded=BLOCKED (probe=SPLICE_BLOCKED) | unloaded=SAFE | tpm=ok
[poc] ================ VM: poc-e2e proof PASS ================

Shirudo PoC E2E: PASS
case: cve-2026-31431 (CVE-2026-31431, mitigation, full-e2e)
result: before=SAFE -> loaded=BLOCKED (probe=SPLICE_BLOCKED) -> unloaded=SAFE -> tpm=ok
meaning: before=path reachable; loaded=attack denied; unloaded=path restored
attestation: verdict ok
```

## `make e2e CASE=cve-2026-31431-broad`

The broad case loads `cve-2026-31431-af-alg-block`, which refuses every AF_ALG
socket. Its expected result is intentionally different:

```text
case: cve-2026-31431-broad (CVE-2026-31431, mitigation, full-e2e)
result: before=SAFE -> loaded=BLOCKED (probe=UNSUPPORTED) -> unloaded=SAFE -> tpm=ok
```

`UNSUPPORTED` means the probe could not create an AF_ALG interface because the
broad fix removed it. The precise case expects `SPLICE_BLOCKED` instead.

## `make e2e-multi`

```text
LAB TOPOLOGY:
  operator: Docker container shirudo-poc (not a target VM)
  registry: not used; artifact copied over 9p
  target VMs: 3 (poc-fleet-canary poc-fleet-prod-1 poc-fleet-prod-2)
  target agent: none; one-shot commands/timers
  VM count at end: 3 running (or 0 with --no-keep)

Shirudo PoC multi-VM E2E: PASS
vm_count: 3
case: cve-2026-31431 (CVE-2026-31431, mitigation, full-e2e)
meaning: before=path reachable; loaded=attack denied; unloaded=path restored
vm: poc-fleet-canary result: before=SAFE -> loaded=BLOCKED (probe=SPLICE_BLOCKED) -> unloaded=SAFE -> tpm=ok
vm: poc-fleet-prod-1 result: before=SAFE -> loaded=BLOCKED (probe=SPLICE_BLOCKED) -> unloaded=SAFE -> tpm=ok
vm: poc-fleet-prod-2 result: before=SAFE -> loaded=BLOCKED (probe=SPLICE_BLOCKED) -> unloaded=SAFE -> tpm=ok

FINAL LAB STATE
target VMs: 3 running (or 0 with --no-keep)
operator: container shirudo-poc; registry: not used
```

Each VM gets its own banner and result. The names are lab labels, not a traffic
splitter. See [Multi-VM E2E](../docs/multi-vm-poc.md).

## `make e2e-registry`

```text
[poc] ============================================================
[poc] REGISTRY E2E: signed package through OCI
[poc] ============================================================
[poc] what this test does:
[poc]   1. build and sign a .bee package on the operator side
[poc]   2. push the package and a signed repository index to a local OCI registry
[poc]   3. boot target VMs and make each one pull the package
[poc]   4. prove: attack blocked -> uninstall -> original state restored -> TPM verdict
[poc] what success looks like:
[poc]   each VM: before SAFE/BROKEN + SPLICE_OK -> installed BLOCKED/SPLICE_BLOCKED
[poc]            -> uninstalled same as before -> tpm=ok
[poc] important limit:
[poc]   targets use a direct OCI tag install; signed-index subscription is not exercised
[poc] ============================================================
[poc] STEP 1/4: build and sign the package
[poc] ============================================================
[poc] ============================================================
[poc] STEP 2/4: push package and signed index
[poc] ============================================================
[poc] ============================================================
[poc] STEP 3/4: targets pull from the registry
[poc] ============================================================
[poc] ============================================================
[poc] REGISTRY TARGET: poc-registry-1
[poc] ============================================================
[poc] [poc-registry-1] RESULT: before=SAFE | installed=BLOCKED/SPLICE_BLOCKED | uninstalled=SAFE | tpm=ok
[poc] ============================================================
[poc] STEP 4/4: summary
[poc] ============================================================

Shirudo PoC registry E2E: PASS
vm_count: 2
delivery: oci-direct-tag
registry: 10.0.2.2:5055 (lab fixture, HTTP, no auth)
package: shirudo/cve-2026-31431-alg-splice-block:1.0.0
vm: poc-registry-1 result: before=SAFE -> installed=BLOCKED/SPLICE_BLOCKED -> uninstalled=SAFE -> tpm=ok
vm: poc-registry-2 result: before=SAFE -> installed=BLOCKED/SPLICE_BLOCKED -> uninstalled=SAFE -> tpm=ok
```

The target uses a direct OCI tag install. The signed index is pushed and
served, but not consumed by this target. See [Registry E2E](../docs/registry-e2e.md).
The separate [signed-index proof](../docs/registry-index.md) consumes it.

## `make e2e-registry-index`

```text
[poc] SIGNED-INDEX E2E: config image -> signed index -> install -> timer -> tamper
[poc] STEP 1/7: build and push package 1.0.0
[poc] STEP 2/7: build and activate the signed config image
[poc] STEP 3/7: target baseline
[poc] STEP 4/7: repo update and install by repository name
[poc] STEP 5/7: push 1.1.0 and upgrade through the repository service
[poc] STEP 6/7: tampered index is refused
[poc] STEP 7/7: uninstall, restore, TPM evidence

Shirudo PoC signed-index E2E: PASS
date: ...
vm_count: 1
delivery: signed-config-image -> signed-index
registry: 10.0.2.2:5055 (lab fixture, HTTP, no auth)
source: shirudo
config_root: <64 hex>
payload_1.0.0: <64 hex>
payload_1.1.0: <64 hex>
install: 1.0.0 from shirudo -> BLOCKED
upgrade: 1.1.0 through shirudo service -> BLOCKED
tampered-index: repo update refused; 1.1.0 still loaded
result: before=SAFE -> 1.0.0=BLOCKED -> 1.1.0=BLOCKED -> tampered-index=refused/still-blocked -> uninstalled=SAFE -> tpm=ok
```

A corrupted index is refused while the installed shield stays loaded. This is
signed-index delivery over an HTTP lab fixture; TLS/auth is separate. See
[Signed-index delivery E2E](../docs/registry-index.md).

## `make mem-report`

```text
host:
  MemTotal: ...
  MemAvailable: ...
  overcommit_memory=0
  ksm_run=0
policy:
  per_vm_gb=4 reserve_gb=2
  two_vms=10G three_vms=14G
vms:
  vm=poc-fleet-canary state=running
    configured_memory=4G
    qemu_vmrss_kb=...
    guest_mem_total_kb=...
    guest_mem_used_kb=...
```

A 4 GB guest does not mean 4 GB of resident host memory; QEMU allocates pages
lazily. See [Memory policy](../docs/memory-policy.md).

## `make vm-list`

```text
poc-e2e                  running
poc-fleet-canary         stopped
quickstart2              running
```

Use the running name for `make shell`:

```bash
make shell VM_NAME=quickstart2
```

## `make lint`

```text
lint: PASS
```

## Meaning of the key words

| Word | Meaning |
|---|---|
| `SAFE` | The reproducer reached the decrypt path and the page cache was not corrupted. `SPLICE_OK` is the proof that the path is reachable. |
| `BROKEN` | The reproducer reached the path and the page cache was modified. |
| `BLOCKED` | The fix refused the AF_ALG/splice path. |
| `SPLICE_OK` | The ordinary copy and the zero-copy splice were both allowed. |
| `SPLICE_BLOCKED` | The ordinary copy worked; only the zero-copy splice was refused. |
| `UNSUPPORTED` | The probe could not create an AF_ALG interface (as in the broad case). |
| `signed loader accepted` | The kernel verified the signed loader against the sealed `.bpf` keyring. |
| `measured` | The load or unload extended the TPM register and appended an eventlog record. |
| `verdict: ok` | The offline verification passed: nonce, attestation key, quote, register, eventlog replay, and state. |

`SAFE` is not a security verdict. The reachability proof is `SPLICE_OK`; the
mitigation proof is `BLOCKED` + the case-specific probe result.
