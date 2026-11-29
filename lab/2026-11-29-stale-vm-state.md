# Stale VM state and the `vm_clean` fix — 2026-11-29

## Symptom

A `make e2e-multi VM_COUNT=3` run stopped during boot with:

```text
[poc] resetting fleet VM poc-fleet-canary
make[1]: warning: .../.stamp is up to date.
[test-vm] error: VM_NAME 'poc-fleet-canary' already has state at
  /workspace/shirudo/build/test-vm/vms/poc-fleet-canary
[test-vm] preserved VM state: ...
make: *** [Makefile:199: vm] Error 1
make: *** [Makefile:66: e2e-multi] Error 2
```

This is **not** a Shirudo assertion failure. The upstream test-VM target refuses
to boot when a named state directory already exists.

## Cause

The multi-VM entry point calls `vm_clean` before `vm_boot`. The old helper
suppressed every clean error:

```bash
docker exec ... make -C testing vm-clean >/dev/null 2>&1 || true
```

If the clean failed (for example because another run held the VM, or a previous
run left the state), the next `vm_boot` failed with the upstream message. The
real clean error was invisible.

## Fix

`scripts/lib.sh` now:

1. skips the clean only when the state directory is absent;
2. prints the clean error if the clean command fails;
3. verifies the state directory is gone before returning;
4. exits with a direct instruction instead of letting `vm_boot` produce a
   confusing "already has state" error.

## Reproduction

To prove the stale-state path is handled:

1. Run two VMs with `KEEP_VMS=1`.
2. Stop both with `vm-stop`, preserving their state directories.
3. Run three VMs with `KEEP_VMS=0`.

The second run found the existing `poc-fleet-canary` and `poc-fleet-prod-1`
states, cleaned them, booted all three, and passed:

```text
Shirudo PoC multi-VM E2E: PASS
date: 2026-11-29T01:34:58Z
vm_count: 3
vm: poc-fleet-canary attestation=ok
vm: poc-fleet-prod-1 attestation=ok
vm: poc-fleet-prod-2 attestation=ok
```

All three `results/multi/*-verify.txt` files ended with `verdict: ok`.

The single-VM path was re-run after the helper change and also passed:

```text
Shirudo PoC E2E: PASS
date: 2026-11-29T01:35:58Z
vm: poc-e2e
attestation: verdict ok
```

## What this does not prove

- It does not make concurrent fleet runs safe; do not run two at once.
- It does not recover a deliberately corrupted VM state; use `vm-reset` for
  that.
- It is a lab-harness fix, not a Shirudo product change.
