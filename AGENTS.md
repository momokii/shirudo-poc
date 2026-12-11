# AGENTS.md — Shirudo PoC Lab

This repository is a reproducible, Docker-based lab for Shirudo, the pre-release eBPF
live-patching platform from OpenAI and Cisco. It is a **test environment**, not a
production deployment guide.

## Source of truth

- Upstream documentation: <https://docs.shirudo.dev/>
- Upstream repository: <https://github.com/shirudo-dev/shirudo>
- This repository's design notes: `docs/`
- The pinned upstream commit is recorded in `scripts/lib.sh` (`SHIRUDO_REF`).

Every factual claim about Shirudo in this repository must carry one of these markers:

- `[docs]` — official Shirudo documentation
- `[docs:openai]` — OpenAI announcement material
- `[repo]` — upstream Shirudo source code or scripts
- `[inference]` — a conclusion of the author, not a source statement

## Guardrails

- The target is the disposable QEMU guest. Never point the lab at the host, staging, or
  production.
- Do not use production signing keys. The lab creates throwaway test keys inside the
  container.
- The container runs `--privileged` because `libguestfs` needs it. Do not mount the Docker
  socket, SSH keys, cloud credentials, or sensitive host directories into it.
- Do not add secrets to the repository, logs, screenshots, or commit messages.
- Do not weaken a test assertion, a security control, or the documented scope to make the
  lab pass.
- Documentation in this repository is English. Keep it concise, accurate, and linked.
- Write for general engineers, not only security specialists. Define jargon on
  first use; link to `docs/explained-simply.md` and `docs/glossary.md`.
- Keep the README documentation index and `scripts/lint.sh` required-file list
  current when adding a page.
- When a command, proof, limitation, or status changes, update the matching
  docs page, README table, `examples/expected-output.md`, and the lab record in
  the same change. `make docs-check` checks structure (links, anchors, fences)
  but cannot detect a semantically stale claim.

## Layout

- `docs/` — plain-language guide, concepts (BPF/TPM), end-to-end process, use
  cases and limits, components, production deployment model, deployment
  environments, multiple targets, multi-VM E2E lab, memory policy, selectable
  cases, CLI reference, start-here, choose-your-path, post-quantum keys,
  expectations, local OCI registry E2E, registry negative/TLS/index proofs,
  signed-index concept, agent authoring,
  architecture, Shirudo context, verification, E2E log reading, operations,
  security, troubleshooting, contributing
- `scripts/` — idempotent entry points used by the Makefile
- `docker/` — the lab image
- `lab/` — raw experiment records
- `cases/` — case catalog and `cases/details/<id>.md` explanations
- `examples/` — expected outputs and reference material
- `src/` — upstream checkout, created by `make bootstrap`; ignored by git
- `results/` — generated evidence; ignored by git

## Git workflow

- Commit each meaningful, verified progress point as a focused commit.
- Push this repository to `origin` at
  <https://github.com/momokii/shirudo-poc.git> after the commit. This is the
  public POC repository.
- Do not force-push. Run `make lint` and `make e2e` (plus `make e2e-multi` when
  the change affects multiple targets) before claiming completion.
- `src/` and `results/` are ignored and must never be pushed.

## Verification

Before claiming a change works:

```bash
bash shirudo-lab help
bash shirudo-lab doctor
make lint
make e2e
make e2e CASE=cve-2026-31431-broad
make e2e-multi CASE=cve-2026-31431 VM_COUNT=2 KEEP_VMS=0
make e2e-registry
```

`make e2e` boots a fresh VM, runs the selected signed-upatch proof, verifies the
TPM evidence, and exits non-zero if any assertion fails. A passing run writes
evidence to `results/`. `make cases` lists the selectable cases.
