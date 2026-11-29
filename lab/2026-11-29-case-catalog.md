# Selectable CVE/vuln case catalog — 2026-11-29

## Goal

Give the PoC a selectable set of CVE/vulnerability cases without pretending that
every upstream detector is a full mitigation proof.

## Sources checked

- `upatches/kernel-cve/manifest.json` — three detectors and their status
- `upatches/kernel-cve/*.bee` — packages, sources, selectors
- `upatches/kernel-cve/sources/cve-2026-31431-.../mitigation/` — precise and
  broad AF_ALG mitigations
- `Documentation/upatches/learn/examples.rst` — detector and mitigation context
- `upatches/java-base64/README.md` — Java Base64 mitigation and its JVM test
- `upatches/java-sql-inj/README.md` — Java SQL-injection demo
- `upatches/app-sandbox/README.md` — PHP2Shell containment, not a PHP fix
- `upatches/kernel-obs/README.md` — observation only

## Classification

| Cases | Status | Why |
|---|---|---|
| `cve-2026-31431`, `cve-2026-31431-broad` | `full-e2e` | Deterministic reproducer + probe + expected signal + signed artifact |
| CVE-2025-71093, CVE-2026-31675, CVE-2026-63984 | `catalog-only` | Detectors; no reproducer in this lab; predicates are `source_derived_unvalidated` |
| `java-base64`, `java-sql-inj` | `catalog-only` | Java/JVM test path, not kernel E2E |
| `app-sandbox` | `catalog-only` | Sandbox contains PHP2Shell impact but does not close the PHP hole |
| `kernel-obs` | `catalog-only` | Observability only; enforces nothing |

## Full-E2E results

Default precise case:

```text
Shirudo PoC E2E: PASS
date: 2026-11-29T03:14:32Z
case: cve-2026-31431 (CVE-2026-31431, mitigation)
result: before=SAFE -> loaded=BLOCKED (probe=SPLICE_BLOCKED) -> unloaded=SAFE -> tpm=ok
```

Broad AF_ALG case, two VMs:

```text
Shirudo PoC multi-VM E2E: PASS
date: 2026-11-29T03:15:54Z
vm_count: 2
case: cve-2026-31431-broad (CVE-2026-31431, mitigation)
vm: poc-fleet-canary result: before=SAFE -> loaded=BLOCKED (probe=UNSUPPORTED) -> unloaded=SAFE -> tpm=ok
vm: poc-fleet-prod-1 result: before=SAFE -> loaded=BLOCKED (probe=UNSUPPORTED) -> unloaded=SAFE -> tpm=ok
```

The broad case passed because the expected after-probe is `UNSUPPORTED`: a
`socket_create` block removes AF_ALG entirely. It is effective but coarse; the
precise case leaves ordinary copying AF_ALG working.

## Catalog-only rejection

```bash
make e2e CASE=java-base64
```

exits non-zero before booting a VM:

```text
[poc] error: CASE 'java-base64' is not a full-E2E case; run 'make cases' or 'make case-info CASE=<id>'
```

That is intentional: the Java case needs a JVM test path, not a kernel E2E.

## Files

- `cases/cases.tsv` — catalog
- `scripts/cases.sh` — `make cases`, `make case-info`
- `scripts/case-config.sh` — full-E2E case variables
- `docs/cases.md` — user-facing guide
- `CASE=<id>` on `make e2e` / `make e2e-multi`

## What this does not prove

- Catalog-only cases are not mitigation proofs.
- The broad case's `UNSUPPORTED` is evidence of a coarse block, not a
  recommendation for production.
- No case tests OCI registry delivery, a physical TPM, or fleet scale.
