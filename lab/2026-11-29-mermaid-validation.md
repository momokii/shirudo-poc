# Mermaid diagram validation — 2026-11-29

## Problem

GitHub could not render the sequence diagram in
`docs/end-to-end-process.md`:

```text
Parse error on line 10:
...tor package; create keys O->>O: buil
Expecting 'participant', 'participant_actor', 'destroy', got 'ACTOR'
```

The sequence message text contained semicolons. Mermaid treats the semicolon
as a statement separator, so the parser split the message into a new statement.

## Fix

Two sequence messages were changed:

```text
- install operator package; create keys
+ install operator package, create keys

- verify signature; load signed loader; attach LSM
+ verify signature, load signed loader, attach LSM
```

## Validation

All `docs/*.md` Mermaid blocks were extracted and rendered with
`@mermaid-js/mermaid-cli` 12.2.0:

```text
TOTAL=21 FAIL=0
```

The changed diagram rendered to an SVG successfully.

## Rule for future edits

Do not put semicolons inside Mermaid message text. Prefer commas or `and`.
Render changed Mermaid blocks before publishing; linking to the GitHub source is
not a render test.
