## What this case is

An Apache/PHP-FPM policy sandbox covering CVE-2026-109618/CVE-2026-109619. It
contains PHP2Shell impact but does **not** close the PHP vulnerability itself.
`[repo]`

## Why it is catalog-only

It needs an Apache/PHP-FPM application and a web request path. The kernel E2E has
no such workload, and treating containment as a fix would overstate the result.
`[repo]`

## What a real proof would need

The upstream sandbox demo, a deterministic exploit request, and evidence that
the impact is contained while the underlying PHP hole remains.

## Run it

```bash
bash shirudo-lab case-info --case app-sandbox
```

This is a catalog entry, not a kernel E2E.

## Read more

- [Selectable cases](../../docs/cases.md)
- [Use cases and boundaries](../../docs/use-cases-and-security-boundaries.md)
