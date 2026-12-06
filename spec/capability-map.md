# Capability Map: Rich-but-layered lab V2

## Purpose

Add the next layer of real Shirudo behavior without making the first successful
path harder for an engineer without a security background.

The map is intentionally small. It selects two capabilities; it is not a
production roadmap.

## Modules

| Module id | Responsibility | Depends on |
|---|---|---|
| `audience-layering` | Keep the four-command core path; add goal-based navigation and a clear advanced track. Move reference detail out of the first-run path. | — |
| `signed-index-delivery` | Add an advanced proof for signed config → repository definition → `bpm repo update` → install → timer/upgrade → tampered-index refusal, with a plain-language concept page. | existing registry proofs; `audience-layering` for its placement |

## Build order

```text
audience-layering
        ↓
signed-index-delivery
```

`audience-layering` is first because it decides where the new proof lives and
what a first-time reader sees. `signed-index-delivery` may reuse the existing
`e2e-registry` and `e2e-registry-negative` machinery.

## Interfaces at the boundary

- `audience-layering` exposes a stable set of reader journeys:
  - “show me the core proof”;
  - “show me what must be refused”;
  - “show me delivery/update”;
  - “show me platform limits”.
- `signed-index-delivery` exposes one command with a documented log contract and
  one concept page. It does not change the core `e2e` contract.

## Explicitly not in this map

- mTLS/client certificates;
- certificate expiry/hostname-mismatch variants;
- physical TPM, production UKI, Secure Boot;
- multi-arch;
- hosted KVM CI;
- fleet collector/SIEM.

Those remain boundary notes or separate hardware/runner work. They are not part
of this V2 map.

## Open decisions for the human

1. Is `signed-index-delivery` the right next depth layer?
2. Should `audience-layering` change only `README.md`, `docs/start-here.md`,
   `docs/cli.md`, and add one navigation page, or also rewrite older pages?
3. Should the advanced proof be a new `e2e-registry-index` command, or a flag on
   the existing `e2e-registry`?
