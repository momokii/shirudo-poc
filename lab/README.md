# Lab records

One file per experiment. Name it `YYYY-MM-DD-short-title.md`.

Each record contains:

1. **Goal** — what the run intended to prove.
2. **Environment** — host, guest kernel, container image, upstream commit, tool
   versions.
3. **Commands** — the commands as run.
4. **Output** — quoted real output, not a summary from memory.
5. **Conclusion** — what was proven and what was not.
6. **Artifacts** — upatch paths, payload digest, register values, evidence
   files.

Rules:

- Do not store private keys, tokens, or personal data.
- Do not rewrite a historical result to make it look better. Add a new section
  with the date and the correction.
- Mark Shirudo claims with `[docs]`, `[docs:openai]`, `[repo]`, or `[inference]`.
- Generated output belongs in `results/` (gitignored); a lab record may quote
  the important lines.

Recent records:

- [`2026-11-25-cve-2026-31431-proof.md`](2026-11-25-cve-2026-31431-proof.md) — the
  original single-VM behavioural and TPM proof.
- [`2026-11-28-public-clone-verification.md`](2026-11-28-public-clone-verification.md)
  — fresh-clone verification.
- [`2026-11-28-multi-vm-e2e.md`](2026-11-28-multi-vm-e2e.md) — the same upatch
  on independent VMs with separate TPM evidence.
- [`2026-11-29-multi-vm-resource-failure.md`](2026-11-29-multi-vm-resource-failure.md)
  — a three-VM run that hit memory pressure, the stale-summary risk, and the
  preflight/cleanup fix.
- [`2026-11-29-source-audit.md`](2026-11-29-source-audit.md) — the official-source
  audit, including the Java upatch correction.
- [`2026-11-29-stale-vm-state.md`](2026-11-29-stale-vm-state.md) — the
  "VM_NAME already has state" error and the `vm_clean` guard.
- [`2026-11-29-memory-policy.md`](2026-11-29-memory-policy.md) — QEMU lazy
  allocation, guest cap vs RSS, and the 4 GB/VM + 2 GB preflight.
- [`2026-11-29-mermaid-validation.md`](2026-11-29-mermaid-validation.md) — the
  sequence-diagram parse error and full Mermaid validation.
- [`2026-11-29-case-catalog.md`](2026-11-29-case-catalog.md) — selectable CVE
  cases, full-E2E vs catalog-only, and the broad-AF_ALG result.
- [`2026-11-29-docs-usage-audit.md`](2026-11-29-docs-usage-audit.md) — audit of
  stale commands/output and the current-version documentation fixes.
- [`2026-11-29-fleet-cleanup-sweep.md`](2026-11-29-fleet-cleanup-sweep.md) —
  leftover `poc-fleet-*` VMs from a larger run and the cleanup-before-preflight
  sweep.
- [`2026-12-01-registry-e2e.md`](2026-12-01-registry-e2e.md) — package build,
  OCI push, two-target install, uninstall, and TPM evidence.
- [`2026-12-03-multi-vm-log-review.md`](2026-12-03-multi-vm-log-review.md) —
  review of the three-target log and its readability.
- [`2026-12-04-pq-signing-key-research.md`](2026-12-04-pq-signing-key-research.md)
  — ML-DSA-87 signing, builder behavior, non-PQ replacement, and rotation.
- [`2026-12-04-expectations-research.md`](2026-12-04-expectations-research.md)
  — best-case conditions, non-guarantees, and the expectations page.
- [`2026-12-04-multi-vm-registry-scope.md`](2026-12-04-multi-vm-registry-scope.md)
  — why `e2e-multi` uses 9p and `registry: not used` is not a product claim.
- [`2026-12-04-gap-analysis.md`](2026-12-04-gap-analysis.md) — what remains
  beyond the current lab proof.
