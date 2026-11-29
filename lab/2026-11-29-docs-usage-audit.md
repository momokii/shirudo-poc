# Documentation usage audit — 2026-11-29

## Goal

Check that the documentation describes the **current** lab interface, not an
older single-case version.

The source of truth is the current `Makefile`, `scripts/`, `cases/cases.tsv`, and
the verified command output. Documentation pages were compared against those.

## Stale items found

| Location | Problem | Fix |
|---|---|---|
| `examples/expected-output.md` | Still showed the old single-case log with no VM phase banners, no `case`, no probe result | Rebuilt around the current single, broad, multi, `mem-report`, and `cases` output |
| `README.md` quick start | Listed only `make e2e`; RAM requirement said 8 GB | Added `make cases`, `CASE`, `e2e-multi`, `mem-report`; clarified 8/10/14 GB |
| `docs/operations.md` | Command table had no `e2e-multi`, `cases`, `case-info`, or `mem-report` | Added them |
| `docs/contributing.md` | Test commands and “add a proof” steps still pointed only at `scripts/e2e.sh` | Added case row, `case-config.sh`, broad/multi commands, expected-output update |
| `AGENTS.md` | Verification commands only ran the single case | Added broad and multi verification |
| `docs/verification.md` | Called itself the only acceptance test | Calls `make e2e` the default; links the case catalog |
| `docs/faq.md` | `UNSUPPORTED` covered only the sysctl cause | Added the broad-case cause and a “choose another case” answer |
| `docs/reading-the-e2e-log.md` | After-probe table only listed `SPLICE_BLOCKED` | Added broad-case `UNSUPPORTED` |
| `lab/2026-11-29-multi-vm-resource-failure.md` | Historical 5 GB guard read as current | Marked it historical and linked the 4 GB policy |

## Current commands documented

```bash
make cases
make case-info CASE=cve-2026-31431-broad
make e2e
make e2e CASE=cve-2026-31431-broad
make e2e-multi
make e2e-multi VM_COUNT=3 KEEP_VMS=0
make e2e-multi CASE=cve-2026-31431-broad VM_COUNT=2
make mem-report
make lint
```

## Verification

- `make lint`: PASS
- Internal links/anchors: none broken
- Code fences: balanced
- External URLs: 55/55 HTTP 200
- Mermaid: 21/21 rendered with `@mermaid-js/mermaid-cli` 12.2.0
- Case selector: default, broad, broad multi, and catalog-only rejection tested
  in `lab/2026-11-29-case-catalog.md`
