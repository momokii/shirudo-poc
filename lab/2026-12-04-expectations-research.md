# Expectations research — 2026-12-04

## Goal

Turn the official “what it does / what it does not” material into a
plain-language expectations page, so a reader does not mistake the PoC for a
production security guarantee.

## Primary sources

- Who is Shirudo for:
  <https://docs.shirudo.dev/start/who-is-shirudo-for.html>
- Security model:
  <https://docs.shirudo.dev/security/security-model.html>
- Threat model:
  <https://docs.shirudo.dev/security/threat-model.html>
- How Shirudo compares:
  <https://docs.shirudo.dev/concepts/comparisons.html>
- Hardening:
  <https://docs.shirudo.dev/operate/plan/hardening.html>
- Interoperability:
  <https://docs.shirudo.dev/operate/plan/interoperability.html>
- System requirements:
  <https://docs.shirudo.dev/operate/plan/system-requirements.html>
- Local lab sources: CVE reproducer, `proof.sh`, `e2e.sh`,
  `e2e-multi.sh`, `e2e-registry.sh`, and `lab/` records.

## Findings used in `docs/expectations.md`

1. Shirudo is for changing what runs in a running kernel, with proof of every
   change: mitigation, hardening, sandboxing, observability. It complements
   live patching and does not replace the fixed kernel.
2. Best-case conditions: exact operation, narrow hook, controlled kernel/TPM/
   UKI, tested exploit and workload, protected key, pinned evidence verifier.
3. A signed artifact proves origin/integrity, not correctness.
4. The main adversary is root without the signing key. Root with kernel write,
   a trusted module, or a kernel exploit goes around the checks.
5. A compromised key can sign for every target; a registry can withhold/replay
   signed content.
6. There is no fleet inventory, push channel, remote management, or general
   attack detection.
7. Interoperability: BPF-based agents/CNI/tracing cannot load on an enforcing
   target; classic BPF is outside the gate.
8. The lab proves one CVE primitive on a test VM, not production readiness.

## Result

Created `docs/expectations.md` with:

- “After the PoC, what may you say?”
- best-case conditions and use cases;
- conditional uses that need validation;
- a “not guaranteed” table;
- an expectation ladder;
- hard limits from the security model;
- a pre-trust checklist;
- lab vs production limits.

## Verification

- `[docs]` claims map to the pages above; `[repo]` claims map to the lab.
- `make lint`: PASS
- links/anchors: none broken
- external URLs: all HTTP 200 in the final scan.

## Note on “best case”

“Best case” is not “most secure”. It means the mechanism fits the use case:
specific path, narrow hook, tested workload, trusted platform, protected key.
A different vulnerability, a broader policy, or a compromised platform changes
the expected outcome.
