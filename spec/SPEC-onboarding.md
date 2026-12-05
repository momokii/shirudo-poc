# Spec: PoC onboarding for non-cybersecurity SWEs — V1

## Objective

A software engineer who knows Linux and Docker, but not eBPF/TPM/security
operations, should be able to understand what this lab does, run the default
proof, read the result, and state its limits without reading the whole
repository.

Success is a **guided path**, not another reference page:

- why the lab exists;
- the operator/target/registry mental model;
- exact commands;
- how to read the log and evidence;
- what the result does and does not prove;
- where to go next for multi-VM, registry, and deeper concepts.

## Users

- Backend/platform/full-stack engineers comfortable with terminals.
- Engineers who have used Docker but not kernel security.
- Reviewers who need a technical explanation without assuming security
  operations knowledge.

## Commands

```bash
./shirudo-lab doctor
./shirudo-lab bootstrap
./shirudo-lab image
./shirudo-lab up
./shirudo-lab e2e
make docs-check
make lint
make test-cli
```

The guide must use the real commands and real output words.

## Project structure

```text
docs/start-here.md        guided path (new)
docs/expectations.md      what can/cannot be protected
docs/reading-the-e2e-log.md line-by-line log meaning
docs/verification.md      exact assertions
docs/concepts.md          eBPF/TPM/boot background
docs/cli.md               command reference
scripts/docs-check.sh     local link/anchor/fence checks
spec/SPEC-onboarding.md   this spec
tasks/plan.md             implementation plan
```

## Code style

Documentation in English. Technical terms are allowed but defined on first use
or linked to the glossary. Prefer short sections, tables, and exact command
blocks. No marketing claims.

## Testing strategy

- `make docs-check`: local Markdown links, anchors, balanced fences, required
  files.
- `make lint`: shell/docs/repository checks.
- `make test-cli`: command-map smoke test.
- `./shirudo-lab e2e`: single-VM real proof.
- `./shirudo-lab e2e-multi --count 2 --no-keep`: multi-VM real proof.
- Registry E2E is referenced but not rerun unless the guide changes its
  commands.

## Boundaries

- Always: run docs-check/lint before commit; keep claims sourced; use the
  existing CLI; preserve E2E assertions.
- Ask first: changing production/security behavior; adding a real registry,
  physical TPM, or production key path.
- Never: weaken tests, claim production readiness, use a production key, or
  hide a known limitation.

## Success criteria

- A new reader can follow one page from prerequisites to a passing `e2e`.
- The page explains operator vs target vs registry and the final VM count.
- The page maps each phase to a real log word and evidence file.
- The page states what the PoC does not prove, linking expectations.
- `make docs-check`, `make lint`, `make test-cli` pass.
- `./shirudo-lab e2e` and `e2e-multi --count 2 --no-keep` pass.
- No existing E2E assertion is weakened.

## Out of scope (deferred)

- Negative signature/tamper tests; signed-index subscription; TLS/auth
  registry; physical TPM/UKI/Secure Boot; fleet operations; multi-arch; hosted
  KVM CI. These are listed in `lab/2026-12-04-gap-analysis.md` and are not part
  of this documentation/onboarding change.
