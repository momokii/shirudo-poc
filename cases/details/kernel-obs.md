## What this case is

An observability package: exec/net/DNS/privilege/file observation. It enforces
nothing; it records activity. `[repo]`

## Why it is catalog-only

There is no mitigation to assert and no reproducer/probe contract. It is useful
for telemetry, not for a “blocked” proof. `[repo]`

## What a real proof would look like

A deterministic event, a check that the event appears in the telemetry output,
and a clear statement that observation is not prevention.

## Run it

```bash
bash shirudo-lab case-info --case kernel-obs
```

## Read more

- [Selectable cases](../../docs/cases.md)
- [What Shirudo can and cannot protect](../../docs/expectations.md)
