# Local OCI registry E2E — 2026-12-01

## Goal

Move beyond the 9p copy: build a signed `.bee`, push it to an OCI registry,
have two independent targets install it through the registry, and verify each
target's TPM evidence.

## Environment

| Item | Value |
|---|---|
| Lab image | `shirudo-poc:2604` |
| Container | `shirudo-poc` |
| Registry | upstream `testing/helper/test-oci-registry.py`, port 5055 |
| Targets | `poc-registry-1`, `poc-registry-2` |
| Transport | QEMU user networking, guest `10.0.2.2:5055` |
| Registry security | HTTP, no auth; lab only |
| Package | `shirudo/cve-2026-31431-alg-splice-block:1.0.0` |

## Command

```bash
make e2e-registry
```

## Output

```text
Shirudo PoC registry E2E: PASS
date: 2026-12-01T00:46:07Z
vm_count: 2
delivery: oci-direct-tag
registry: 10.0.2.2:5055 (lab fixture, HTTP, no auth)
package: shirudo/cve-2026-31431-alg-splice-block:1.0.0
payload: 01877ca7235ed65e6332cc840d56b21b73cb56868f752e05b65616d5c6cd444e
note: signed package and signed index were pushed; each target used direct OCI tag install, so signed-index subscription is not exercised
vm: poc-registry-1 result: before=SAFE -> installed=BLOCKED/SPLICE_BLOCKED -> uninstalled=SAFE -> tpm=ok
vm: poc-registry-2 result: before=SAFE -> installed=BLOCKED/SPLICE_BLOCKED -> uninstalled=SAFE -> tpm=ok
```

Each target has its own `results/registry/<vm>-verify.txt` with `verdict: ok`.

## Sectioned output

The registry log now uses explicit banners:

```text
[poc] ============================================================
[poc] REGISTRY E2E: signed package through OCI
[poc] ============================================================
[poc] what this test does: ...
[poc] what success looks like: ...
[poc] important limit: ...
[poc] ============================================================
[poc] STEP 1/4: build and sign the package
...
[poc] REGISTRY TARGET: poc-registry-1
...
[poc] [poc-registry-1] RESULT: before=SAFE | installed=BLOCKED/SPLICE_BLOCKED | uninstalled=SAFE | tpm=ok
[poc] STEP 4/4: summary
```

A later one-target run after this change passed at
`2026-12-03T14:56:35Z`: `verdict: ok`.

## What was exercised

- `bpm build` produced a signed `.bee` package.
- `bpm push` uploaded the package and signed the repository index.
- The registry served the package and `shirudo/bpm-index:stable`.
- Each target pulled the package through the OCI registry.
- `bpm install` loaded the signed loader, blocked the reproducer, and
  measured the load.
- `bpm uninstall` unloaded and detached the upatch.
- The unloaded state matched the pre-install state.
- TPM evidence verified for each target.

## Iterations and fixes

| Failure | Cause | Fix |
|---|---|---|
| Registry port 5055 already in use | A manually started fixture was still running | `registry_stop` now reads the PID explicitly and the orphan was killed |
| `mkdir: cannot create directory ''` | Registry environment variables were not passed into the container shell | pass `REGISTRY_ROOT`, `REGISTRY_PID`, `REGISTRY_READY`, `REGISTRY_LOG` |
| `bpm build` keys directory not usable | Host UID path was passed into a root container | use the container's root-owned test key path |
| `bpm build` invalid Beefile | Source directory was a symlink | copy the package context and source, then symlink only `vendor` and `bpf` |
| Attestation `verdict: fail` | predicted payload digest came from a separately built `.upatch` | extract the payload digest from the package `.bee` itself |

## What it does not prove

- **Signed-index subscription** — target used direct `bpm install oci://...:tag`;
  the signed index was pushed but not consumed by the target.
- **TLS/auth** — HTTP fixture, no auth.
- **Timer upgrade** — install/uninstall were manual.
- **Production registry, physical TPM, production UKI, fleet scale.**

Those are documented in [`docs/registry-e2e.md`](../docs/registry-e2e.md).
