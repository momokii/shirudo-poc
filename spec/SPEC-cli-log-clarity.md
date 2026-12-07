# Spec: CLI and log clarity — V1

Status: implemented

## Objective

Make the first CLI contact and the running proof understandable to a software
engineer without a security background, without changing any proof contract.

The user should be able to answer, from the terminal alone:

- Which command is the core path?
- What does this proof demonstrate?
- What should I see if it works?
- What does it not prove?
- Where is the detailed documentation?

## Commands

Existing commands stay unchanged. The default `./shirudo-lab` output gains:

- a “Start here” block;
- a “What do you want to prove?” map;
- grouped command categories.

`./shirudo-lab help <proof>` gains a short explanation, expected result,
non-guarantee, and docs link before its options.

Before a proof starts, `./shirudo-lab` prints a short banner with the same
information.

## Structure

- `shirudo-lab` — help text and proof banners.
- `scripts/e2e.sh` — core proof intro matching the registry proofs.
- `docs/cli.md` — describe the help/output and how to read it.
- `scripts/cli-test.sh` — assert the help content and proof banner.
- `README.md` — only if the quick-start needs a pointer.

## Testing Strategy

- `make test-cli` checks help headings, per-proof help, and dry-run output.
- `make docs-check` and `make lint` pass.
- One real `./shirudo-lab e2e` run confirms the new core log banner and the
  existing PASS contract.

## Boundaries

- Always: preserve command semantics, options, exit codes, and proof
  assertions.
- Ask first: adding a new proof or changing a Makefile target.
- Never: hide a limitation, add a security claim, or change a PASS condition.

## Success Criteria

- Default help shows the four-command core and the proof map.
- `help <proof>` states what it does, expected result, limits, and docs.
- A running proof prints a concise intro before its first step.
- Existing E2E contracts still pass.
- `make test-cli`, `make docs-check`, and `make lint` pass.
- CI passes.

## Out of Scope (Deferred)

- New proof types or protocol support.
- mTLS, multi-arch, physical TPM, fleet, hosted CI.
- Interactive TUI or color-dependent output.

## Open Questions

None.
