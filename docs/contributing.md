# Contributing

This repository is a lab, not a product. Changes must keep the lab
reproducible, safe, and honest about what it proves.

## Documentation rules

- Write documentation in English.
- Write for a general engineer, not a security specialist. Define jargon on
  first use and link to [Explained simply](explained-simply.md) or the
  [glossary](glossary.md) where it helps.
- Add a plain-language summary to any page that introduces a new concept.
- If you add a page, link it from `README.md` and add it to the required-file
  list in `scripts/lint.sh`.
- Cite claims about Shirudo with `[docs]`, `[docs:openai]`, `[repo]`, or
  `[inference]`. A claim without a marker is treated as unverified.
- Prefer links to primary sources over summaries. The official docs are
  <https://docs.shirudo.dev/> and the repository is
  <https://github.com/shirudo-dev/shirudo>.
- Include a diagram when the change affects the architecture, trust chain,
  lifecycle, or agent workflow. Mermaid is supported by GitHub and most
  Markdown viewers.
- Keep commands copy-pasteable and paths relative to this repository.
- Do not claim more than the evidence shows. "The lab proves X on the test VM"
  is different from "Shirudo is secure in production".
- When a command, proof, limitation, or status changes, update the matching
  page, README table, `examples/expected-output.md`, and lab record in the same
  change. `make docs-check` checks structure, not semantic freshness.

## Making a change

1. State the scope and the files you will change.
2. Keep the diff focused. Do not mix documentation, scripts, and VM changes in
   one commit unless they are one logical change.
3. Do not weaken `scripts/e2e.sh` assertions, the security guardrails, or the
   pinned upstream commit to make a run pass.
4. Run the checks:

```bash
make lint
make test-cli
bash shirudo-lab e2e
bash shirudo-lab e2e --case cve-2026-31431-broad
bash shirudo-lab e2e-multi --case cve-2026-31431 --count 2 --no-keep
bash shirudo-lab e2e-registry
bash shirudo-lab e2e-registry-index
```

5. Report the exact commands and their output. A passing E2E writes
   `results/e2e-summary.txt` and `results/e2e-verify.txt`.

## Adding a new proof

To add a new CVE or shield:

1. Use an upstream fixture or source under
   `src/shirudo/upatches/kernel-cve/sources/`; do not invent an exploit.
2. Add the asset to the lab image or build it in the E2E script.
3. Run the attack path as an unprivileged user where possible.
4. Add a row to `cases/cases.tsv` and the full-E2E details to
   `scripts/case-config.sh`; see [Selectable cases](cases.md).
5. Add assertions for the before, loaded, and unloaded states.
6. If the proof uses OCI delivery, add it to `scripts/e2e-registry.sh` or the
   appropriate registry script and document the direct-tag/index limitation.
7. Add the expected output and limitations to `docs/verification.md` and
   `examples/expected-output.md`.
8. Update the lab record in `lab/` with actual output, not a summary from
   memory.
9. Verify the TPM evidence for the exact event sequence you ran.

If the new proof requires a registry or tree, keep it in a separate script and
document the additional services. Do not make the first proof depend on the
registry.

## Style

- Use `set -euo pipefail` in shell scripts.
- Prefer idempotent scripts over one-off commands.
- Quote variables.
- Use `docker exec` without a TTY for automation and `-it` only for interactive
  shells.
- Keep scripts POSIX-friendly where possible; the lab runs them with Bash.
- Add comments for non-obvious container or VM workarounds.

## Commit style

Use a short imperative subject and explain the why in the body when needed.

```text
feat: add reproducible E2E lab

- add Makefile and scripts
- document architecture, verification, and operations
- pin upstream checkout and kernel artifact
```

## License and attribution

The lab scripts and documentation are BSD-2-Clause. Shirudo is cloned from
upstream and remains under its own BSD-2-Clause license. Do not vendor
third-party code without recording its license and source.
