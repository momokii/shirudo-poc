# Selectable CVE and vulnerability cases

The lab started with one full proof: the precise CVE-2026-31431 splice-block
upatch. It now has a **case catalog** so you can see what else the upstream tree
provides, what is ready for a full E2E, and what is only a build/catalog case.

The catalog is deliberately honest: only a case with a deterministic reproducer,
a probe, and an expected signal is marked `full-e2e`. A detector without a
trigger is not presented as a mitigation proof.

## Commands

```bash
make cases                              # list every case and status
make case-info CASE=cve-2026-31431-broad
make e2e CASE=cve-2026-31431            # default, precise mitigation
make e2e CASE=cve-2026-31431-broad      # broad AF_ALG mitigation
make e2e-multi CASE=cve-2026-31431 VM_COUNT=2
```

`CASE` defaults to `cve-2026-31431`. A `catalog-only` case is rejected by
`make e2e`; use the upstream package/test environment described below.

## Full E2E cases

| Case | Mitigation | Before | After load | Trade-off |
|---|---|---|---|---|
| `cve-2026-31431` | `cve-2026-31431-alg-splice-block` | `SPLICE_OK` | `BLOCKED` + `SPLICE_BLOCKED` | Precise: refuses only AF_ALG `MSG_SPLICE_PAGES`; ordinary copying AF_ALG still works |
| `cve-2026-31431-broad` | `cve-2026-31431-af-alg-block` | `SPLICE_OK` | `BLOCKED` + `UNSUPPORTED` | Broad: refuses every AF_ALG socket; effective but removes all AF_ALG use |

Both use the same reproducer and probe. The difference is the expected probe
result after load:

- `SPLICE_BLOCKED` means copying `sendmsg` worked and only the zero-copy splice
  was refused. This is the precise fix.
- `UNSUPPORTED` means the probe could not create an AF_ALG interface at all.
  This is the broad `socket_create` fix; it is a valid mitigation but too coarse
  for a target that needs AF_ALG for other crypto work `[repo]`.

The broad case is useful for comparing **precision vs coverage**, not as the
default recommendation.

## Catalog-only cases

| Case | CVE | Kind | Why it is catalog-only |
|---|---|---|---|
| `cve-2025-71093` | CVE-2025-71093 | kernel detector | Counts e1000 TBI frames of length 0; no reproducer in this lab; predicate is `source_derived_unvalidated` |
| `cve-2026-31675` | CVE-2026-31675 | kernel detector | Counts netem packets with an empty linear head; no reproducer in this lab |
| `cve-2026-63984` | CVE-2026-63984 | kernel detector | Counts RPL source-routing headers with `n + 1 > 127`; no reproducer in this lab |
| `java-base64` | CVE-2026-114938 | Java agent | Mitigates the x64 AVX-512 Base64 tail-underflow inside a JVM; needs a Java runtime/test harness, not the kernel E2E |
| `java-sql-inj` | — | Java agent | Blocks structural SQL injection before JDBC; needs the Java/H2 demo environment |
| `app-sandbox` | CVE-2026-109618, CVE-2026-109619 | policy sandbox | Apache/PHP-FPM containment; contains PHP2Shell impact but does **not** close the PHP hole |
| `kernel-obs` | — | observability | Exec/net/DNS/privilege/file tables; enforces nothing |

The three kernel detectors are described in the upstream
[examples documentation](https://github.com/shirudo-dev/shirudo/blob/main/Documentation/upatches/learn/examples.rst)
and listed in the
[kernel-cve manifest](https://github.com/shirudo-dev/shirudo/blob/main/upatches/kernel-cve/manifest.json)
`[repo]`. The manifest marks their predicates as
`source_derived_unvalidated`: derived from the fix, not checked against an
exploit `[repo]`.

The Java Base64 case is documented in the
[java-base64 README](https://github.com/shirudo-dev/shirudo/blob/main/upatches/java-base64/README.md)
and tested with `upatches/test/build.sh`; it is a mitigation inside the JVM, not
a kernel E2E `[repo]`. The SQL-injection and sandbox demos have their own
READMEs and are not CVE-blocking proofs for this lab `[repo]`.

## Why not make every case selectable?

A useful E2E needs:

1. a deterministic trigger (reproducer);
2. a signal that distinguishes reachable from blocked (probe);
3. an expected result for the before, loaded, and unloaded states;
4. a signed artifact that can be built by this harness.

The detectors have (4), but not (1)–(3) in this repository. The Java cases have
their own test path. Marking them `full-e2e` without those pieces would turn a
catalog entry into a false proof.

## Adding a case

For a new **full E2E** case:

1. Put the mitigator source in the upstream tree or add a lab-local source.
2. Add a reproducer and a probe that print stable words.
3. Add a row to [`cases/cases.tsv`](../cases/cases.tsv) with status `full-e2e`.
4. Add the case variables to [`scripts/case-config.sh`](../scripts/case-config.sh):
   upatch name, source, reproducer, probe, expected after-probe, and the
   experiment/fix/success text.
5. Run both:

```bash
make e2e CASE=<id>
make e2e-multi CASE=<id> VM_COUNT=2 KEEP_VMS=0
```

6. Add the evidence to a lab record and update this page.

A catalog-only case does not need a fake E2E. It needs a clear status and the
upstream path that owns it.

## Related

- [Verification](verification.md) — the E2E contract
- [Reading the E2E log](reading-the-e2e-log.md) — what the words mean
- [Use cases and security boundaries](use-cases-and-security-boundaries.md) —
  what a mitigation can and cannot prove
- [Multi-VM E2E](multi-vm-poc.md) — independent targets
