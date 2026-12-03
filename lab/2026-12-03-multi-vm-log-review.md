# Multi-VM log review — 2026-12-03

## Scope

Reviewed the user's `./shirudo-lab e2e-multi --count 3` run (three targets,
`poc-fleet-canary`, `poc-fleet-prod-1`, `poc-fleet-prod-2`) and the raw
`results/multi-summary.txt`.

## Functional result

PASS.

- Three independent VMs booted.
- Memory preflight: 14 GB available, 14 GB required.
- Every VM: before `SAFE`/`BROKEN` + `SPLICE_OK`.
- Load: `signed loader accepted`, `measured`.
- After load: `BLOCKED`, `SPLICE_BLOCKED`.
- Unload: before state restored, `SPLICE_OK`.
- TPM verdict: `ok` on every VM.

The final summary has the expected three `result` lines and `vm_count: 3`.

## Lab topology and final count

The log now prints `LAB TOPOLOGY` before boot and `FINAL LAB STATE` at the end.
For `--count 3` without `--no-keep`, the end state is 3 target VMs running;
with `--no-keep`, it is 0. The operator is the Docker container, not a VM; the
registry is not used in this multi-VM proof.

## Readability

The raw summary file is clean: one field per line (checked with `cat -A`). The
apparent concatenation in the pasted terminal output is terminal wrapping/CR
display, not malformed summary fields.

The boot chatter from QEMU/test-vm is still global and appears before the proof.
That is useful for debugging but noisy for a first-time reader. To orient the
reader earlier, `e2e-multi` now starts with:

```text
MULTI-VM E2E: one signed upatch on independent targets
what this test does: ...
what success looks like: ...
delivery: 9p share; use e2e-registry for the OCI delivery proof
```

Each target still has its own `VM:` banner and `PHASE 1/4`–`PHASE 4/4` sections.

## Recommendations

- Use `./shirudo-lab` rather than `bash shirudo-lab`; both work, but the first
  uses the executable/shebang directly.
- Keep boot logs for debugging; use `--dry-run` for a no-op preview.
- For a quieter run, redirect the full output to a log file and read the
  `results/multi-summary.txt` for the compact result.
- The registry proof uses `REGISTRY E2E`, `STEP 1/4`–`STEP 4/4`, and
  `REGISTRY TARGET` banners; it is the page to read for delivery.

## Limits

This is still a lab: 9p delivery for multi-VM, swtpm, test kernel, no signed
index subscription. `make e2e-registry` adds direct OCI tag install only.
