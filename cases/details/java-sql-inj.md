## What this case is

A Java agent that blocks structural SQL injection before JDBC. It protects a
Java application, not a kernel operation. `[repo]`

## Why it is catalog-only

It needs the Java/H2 demo environment and an application request flow. The
kernel E2E cannot exercise JDBC or prove the agent's policy. `[repo]`

## What a real proof would need

The upstream Java demo, a deterministic SQL-injection request, and a probe
showing the request is refused before it reaches the database.

## Run it

```bash
bash shirudo-lab case-info --case java-sql-inj
```

This lab does not present it as a kernel E2E.

## Read more

- [Selectable cases](../../docs/cases.md)
