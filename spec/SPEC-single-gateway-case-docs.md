# Spec: single gateway and per-case explanations — V1

Status: implemented

## Objective

Keep `shirudo-lab` as the one documented gateway. The canonical invocation is
`bash shirudo-lab`; `./shirudo-lab` remains an equivalent executable form.

Every selectable case must explain, through the same gateway:

- what the case is;
- what the proof or catalog entry does;
- how to run it, or why it is not a full E2E;
- what success looks like;
- what it does not prove.

## Commands

Canonical:

```bash
bash shirudo-lab cases
bash shirudo-lab case-info --case cve-2026-31431
bash shirudo-lab e2e --case cve-2026-31431
bash shirudo-lab help e2e
```

Equivalent executable form:

```bash
./shirudo-lab ...
```

## Structure

- `shirudo-lab` — canonical usage text and existing dispatcher.
- `scripts/cases.sh` — list cases and print row plus the per-case detail file.
- `cases/details/<id>.md` — one explanation for every case in `cases/cases.tsv`.
- `docs/cases.md` — complete case index, commands, status, and links.
- `docs/cli.md` — canonical gateway and `case-info` behavior.
- `scripts/cli-test.sh` — assert `bash shirudo-lab` and both case types.

## Testing Strategy

- `bash shirudo-lab help`, `cases`, and both full/catalog `case-info` calls.
- `bash shirudo-lab --dry-run e2e`.
- No fake E2E for catalog-only cases.
- `make docs-check`, `make lint`, `make test-cli`.

## Boundaries

- Always: preserve Makefile/scripts as implementation; preserve case status
  honesty; keep one gateway.
- Ask first: changing case statuses or adding a new full E2E.
- Never: turn a catalog-only case into a fake proof; claim an unrun case passes.

## Success Criteria

- `bash shirudo-lab` works from the repo root for help, list, info, and dry-run.
- `case-info` prints a human-readable explanation for all 9 cases.
- `docs/cases.md` links every case detail.
- Every detail file states run/expected/not-proved or why no E2E.
- CLI tests and docs/lint pass.

## Out of Scope (Deferred)

- New CVE cases.
- Running Java/sandbox demos in this kernel lab.
- Multi-arch, hardware, fleet, or new delivery protocols.

## Open Questions

None.
