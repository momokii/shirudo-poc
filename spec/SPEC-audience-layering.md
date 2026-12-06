# Spec: Audience layering — V1

Status: implemented

## Objective

Keep the lab deep without making the first successful path harder. A reader
must be able to choose a journey by intent instead of reading a feature
inventory.

Audience: engineers who can use Linux and Docker but do not know eBPF, LSM, TPM,
or CVE mechanics.

## Commands

Existing commands stay valid:

```bash
./shirudo-lab bootstrap
./shirudo-lab image
./shirudo-lab up
./shirudo-lab e2e
```

The new navigation is documentation-only; no command semantics change.

## Structure

- `docs/choose-your-path.md` — goal-based router.
- `README.md` — shorten the first-run feature inventory and link the router.
- `docs/start-here.md` — keep the four-command core, move optional proofs into
  a clearly labelled advanced section.
- `docs/cli.md` — show that advanced commands are optional.
- `scripts/docs-check.sh` — require the new router page.

## Code style

Prose in the existing voice: concrete, short sentences, explicit “what this
does not prove”. No marketing claims.

## Testing strategy

- `make docs-check` must pass with the new page and links.
- `make lint` and `make test-cli` must pass.
- No E2E contract changes in this module.

## Boundaries

- Always: preserve the core four-command path; keep source markers.
- Ask first: rewriting existing advanced pages wholesale.
- Never: remove limits, weaken assertions, or make advanced work look required.

## Success criteria

- A first-time reader can identify the core path and optional paths in under a
  minute.
- The core path is still exactly four commands.
- Advanced proofs are labelled optional and point to their own pages.
- Docs checks, lint, and CLI smoke tests pass.

## Out of scope (deferred)

- Rewriting every existing page.
- New interactive proofs (that is `signed-index-delivery`).
- mTLS, multi-arch, physical TPM, fleet, hosted CI.

## Open questions

None.
