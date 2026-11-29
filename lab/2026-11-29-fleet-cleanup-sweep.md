# Fleet cleanup sweep — 2026-11-29

## Problem

A three-VM run left `poc-fleet-prod-2` running. A later
`make e2e-multi VM_COUNT=2` resets only the two names in its current list
(`canary`, `prod-1`), so `prod-2` survived and consumed RAM. It also made the
next 3-VM preflight see less free memory than expected.

## Fix

In default-name mode, `scripts/e2e-multi.sh` now enumerates every existing
`poc-fleet-*` state directory and cleans it **before** the memory preflight. An
explicit `E2E_VM_NAMES` list still touches only the names supplied.

## Verification

Before the run:

```text
poc-e2e                  running
poc-fleet-prod-2         running
quickstart2              running
```

Run:

```bash
make e2e-multi VM_COUNT=2 KEEP_VMS=0
```

Output:

```text
[poc] resetting fleet VM poc-fleet-canary
[poc] resetting fleet VM poc-fleet-prod-1
[poc] resetting fleet VM poc-fleet-prod-2
[poc] memory preflight: 15G available, 10G required
...
Shirudo PoC multi-VM E2E: PASS
date: 2026-11-29T03:57:13Z
vm_count: 2
```

After the run:

```text
poc-e2e                  running
quickstart2              running
```

No fleet VM was left behind. The two completed VMs had `verdict: ok`.

## Why the guard remains

The sweep removes only the lab's own default fleet names. Other VMs
(`poc-e2e`, `quickstart2`, unrelated containers) still count toward
`MemAvailable`; the preflight is still needed.
