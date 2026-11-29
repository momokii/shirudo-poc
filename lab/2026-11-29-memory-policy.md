# Memory policy measurement — 2026-11-29

## Goal

Explain why two or three VMs with `-m 4G` do not show 8–12 GB resident memory,
and choose a preflight guard based on the guest cap rather than `htop`.

## Sources

- QEMU user documentation: <https://www.qemu.org/docs/master/system/qemu-manpage.html>
- Linux overcommit accounting:
  <https://www.kernel.org/doc/Documentation/vm/overcommit-accounting>
- Local test-VM configuration:
  - `TEST_VM_MEMORY ?= 4G` in `src/shirudo/testing/Makefile`
  - `-m "$MEMORY"` in `src/shirudo/testing/vm/run.sh`
  - the QEMU command has no `-mem-path` or `-mem-prealloc`

## Measurements

`make mem-report` on the host, with three VMs represented:

```text
host:
  MemTotal:       23384480 kB
  MemAvailable:   18296296 kB
  CommitLimit:    26372296 kB
  Committed_AS:   20935188 kB
  overcommit_memory=0
  ksm_run=0
policy:
  per_vm_gb=4 reserve_gb=2
  two_vms=10G three_vms=14G
vms:
  configured_memory=4G
  qemu_vmsize_kb=6811560
  qemu_vmrss_kb=1209136
  qemu_pss_kb=1206466
  guest_mem_total_kb=4034488
  guest_mem_available_kb=3751368
  guest_mem_used_kb=283120
  guest_mem_used_percent=7.02
```

The other VMs showed similar numbers: about 1.2 GB QEMU RSS and about 280 MB
guest use for a 4 GB guest.

## Reading

- `-m 4G` sets the guest RAM cap.
- The harness does not use `-mem-path`; `-mem-prealloc` only applies with
  `-mem-path`, so guest pages are allocated lazily.
- KSM is off (`ksm_run=0`), so this is not page deduplication.
- Overcommit mode is `0` (heuristic); `MemAvailable` and `Committed_AS` are
  different views and neither is a promise of zero risk.
- `htop` shows resident pages, not the configured cap.

## Policy

Use **4 GB per VM + 2 GB reserve**:

- 2 VMs: 10 GB
- 3 VMs: 14 GB

This matches `TEST_VM_MEMORY=4G` and leaves room for QEMU overhead. The old
5 GB/VM guard was conservative; it was lowered after this measurement. If
`TEST_VM_MEMORY` grows above 4 GB, raise `MEM_PER_VM_GB` too.

## Verification

`make e2e-multi VM_COUNT=3 KEEP_VMS=0` passed with the 4/2 policy at
`2026-11-29T01:50:45Z`; all three `verdict: ok`. The earlier 4/2 attempt failed
only because the canary had an extra load/unload eventlog; a fresh state passed.
