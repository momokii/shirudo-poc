# Multi-VM resource failure and guard — 2026-11-29

## Goal

Run the three-target proof with the then-current code and `KEEP_VMS=0`.

## What happened

Command:

```bash
make e2e-multi VM_COUNT=3 KEEP_VMS=0
```

The three VMs booted, the upatch was built and signed, and the proof started on
`poc-fleet-canary`. It stopped before the first assertion with:

```text
[poc] running the proof on VM poc-fleet-canary
make: *** [Makefile:66: e2e-multi] Error 2
```

`make vm-list` then showed `poc-fleet-canary` as **stopped**, while
`poc-fleet-prod-1` and `poc-fleet-prod-2` were still running. There was no
assertion message, no `BLOCKED`/`SAFE` result, and no new TPM evidence from the
canary. The host also had the pre-existing `quickstart2` VM running.

The old `results/multi-summary.txt` from an earlier two-VM PASS was still
present. That is the dangerous part: a failed run could be mistaken for a pass if
someone read the summary without checking its timestamp and VM count.

## Diagnosis

The canary QEMU process was no longer running. The proof's first command is an
SSH command to that VM, so the script exited under `set -e` before printing an
assertion. The run had three 4 GB test VMs plus the pre-existing 4 GB
`quickstart2` VM on a 22 GB host. The failure is consistent with host memory
pressure, not with a failed Shirudo assertion.

The old summary was not cleared because cleanup ran after the memory preflight
and before the proof, but the preflight did not exist yet. A failed run therefore
left a stale PASS file.

## Fix

`scripts/e2e-multi.sh` now:

1. removes `results/multi-summary.txt` and `results/multi/*` **before** the
   preflight and before booting any VM;
2. checks `MemAvailable` and originally required **5 GB per VM + 2 GB reserve**
   (12 GB for two VMs, 17 GB for three); the later measurement reduced the
   default to **4 GB + 2 GB** (10 GB for two, 14 GB for three), see
   [Memory policy](../docs/memory-policy.md);
3. refuses with a clear message instead of booting into memory pressure.

The 5 GB figure was deliberately above the 4 GB guest size to cover QEMU
overhead; it is an `[inference]`, not a Shirudo product requirement.

A later measurement showed that QEMU allocates the guest RAM lazily: the guest
cap is 4 GB, but an idle guest used about 280 MB and QEMU RSS was about 0.85–1.2
GB. The default was therefore aligned to the configured cap: **4 GB/VM + 2 GB
reserve**. See [Memory policy](../docs/memory-policy.md) for the QEMU/KSM evidence.

`make e2e-multi` also keeps `MEM_PER_VM_GB` and `MEM_RESERVE_GB` configurable,
but lowering them is an explicit operator choice.

## Verification after the fix

With the script's own fleet VMs stopped and enough memory free, the final
three-VM run completed:

```text
Shirudo PoC multi-VM E2E: PASS
date: 2026-11-29T01:13:59Z
upstream: 4973f9b
vm_count: 3
payload: 8be0eb0cfa575698c7c2fb85b0722130bc6c29e60d636d026f304de9734dd686
vm: poc-fleet-canary attestation=ok
vm: poc-fleet-prod-1 attestation=ok
vm: poc-fleet-prod-2 attestation=ok
[poc] KEEP_VMS=0: stopping the fleet VMs
```

The three `results/multi/*-verify.txt` files all ended with `verdict: ok`, and
the fleet VMs were gone from `make vm-list` after the run.

## What this does not prove

- It does not prove that three VMs fit on every host; the preflight is a guard,
  not a capacity plan.
- It does not prove registry delivery, a physical TPM, a production UKI, or
  fleet scale.
- It does not change the single-VM result; that path was re-run separately and
  passed.

See [Multi-VM E2E lab](../docs/multi-vm-poc.md).
