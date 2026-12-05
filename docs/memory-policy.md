# Memory policy for the lab VMs

Short answer: **`-m 4G` is a guest RAM cap, not four gigabytes of resident host
memory.** The test harness does not use `-mem-path` or `-mem-prealloc`, so QEMU
allocates host pages as the guest touches them. An idle guest therefore uses far
less than 4 GB, and `htop` can show a small resident set while the VM still has a
4 GB guest.

This is a host/QEMU lab policy, not a Shirudo product requirement.

## What the harness actually configures

| Setting | Value | Evidence |
|---|---|---|
| Guest RAM | `4G` | `TEST_VM_MEMORY ?= 4G` in [`testing/Makefile`](https://github.com/shirudo-dev/shirudo/blob/main/testing/Makefile) `[repo]` |
| QEMU argument | `-m "$MEMORY"` (`4G`) | [`testing/vm/run.sh`](https://github.com/shirudo-dev/shirudo/blob/main/testing/vm/run.sh) `[repo]` |
| Preallocation | none | No `-mem-path` / `-mem-prealloc` in the QEMU command `[repo]` |
| Host overcommit | `0` (heuristic) | `cat /proc/sys/vm/overcommit_memory` `[inference]` |
| KSM | `0` (off) | `cat /sys/kernel/mm/ksm/run` `[inference]` |
| Guest idle use | about 280 MB | `result/boot-memory` from a running VM `[repo]` |
| QEMU resident set | about 0.85–1.2 GB | `ps`/`result/host-memory` `[repo]` |

QEMU documents `-m` as the guest startup RAM and documents `-mem-prealloc` as
preallocation **when using `-mem-path`**:
<https://www.qemu.org/docs/master/system/qemu-manpage.html>. The harness passes
neither, so the guest's unused pages are not host-resident.

The Linux overcommit document describes mode `0` as heuristic overcommit: it
allows normal virtual allocations while refusing obvious wild ones:
<https://www.kernel.org/doc/Documentation/vm/overcommit-accounting>.

## Why `htop` looked small

With two idle VMs you may see roughly one to two gigabytes in `htop`, not eight.
That is the resident working set, not the configured cap. The guest has not
touched most of its 4 GB, the host has not allocated those pages, and KSM is not
deduplicating anything (it is off). The guest can still grow toward 4 GB if the
workload touches more pages.

Do **not** use the current `htop` number as proof that another VM costs nothing:
the cap matters for worst-case planning.

## The preflight policy

`make e2e-multi` reserves:

```text
4 GB per test VM + 2 GB host reserve
```

So:

| Targets | Preflight requirement |
|---|---|
| 2 VMs | 10 GB |
| 3 VMs | 14 GB |

This is deliberately based on the **configured guest cap**, not current RSS.
The 4 GB matches `TEST_VM_MEMORY`; the 2 GB reserve covers QEMU/emulator
overhead and the host. If you change `TEST_VM_MEMORY` above 4 GB, raise
`MEM_PER_VM_GB` too.

The values are configurable:

```bash
make e2e-multi MEM_PER_VM_GB=5 MEM_RESERVE_GB=2
```

That is more conservative, not more "correct"; it reserves one extra gigabyte
per VM.

## Inspect the current state

```bash
make mem-report
```

The report prints:

- host `MemTotal`, `MemAvailable`, overcommit mode, and KSM state;
- each VM's configured memory;
- the guest's total/used memory from `result/boot-memory`;
- the QEMU resident set from `result/host-memory`.

A VM with a 4 GB guest and a small resident set is expected; a VM with a 4 GB
guest and a resident set near 4 GB has touched most of its pages.

## What would make the resident set equal the cap?

- `-mem-prealloc` with `-mem-path` (QEMU preallocation);
- a workload that touches every guest page;
- a host memory backend configured with `prealloc=on`.

The lab does not use those. Enabling preallocation would make `htop` match the
cap more closely, but it would also reduce how many VMs fit and is unnecessary
for this proof.

## Sources

- QEMU user documentation: <https://www.qemu.org/docs/master/system/qemu-manpage.html>
- Linux overcommit accounting: <https://www.kernel.org/doc/Documentation/vm/overcommit-accounting>
- Local harness: [`testing/Makefile`](https://github.com/shirudo-dev/shirudo/blob/main/testing/Makefile) and
  [`testing/vm/run.sh`](https://github.com/shirudo-dev/shirudo/blob/main/testing/vm/run.sh)
- [Multi-VM E2E lab](multi-vm-poc.md)
