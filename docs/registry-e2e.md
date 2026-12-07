# Local OCI registry E2E

The first lab proofs copy the `.upatch` directly into the guest over a 9p
share. This page covers the next step: **build a signed package, push it to an
OCI registry, and have a target install it through the registry**.

It is still a lab. The registry is the upstream test fixture, served over
HTTP with no authentication; it is not a production registry.

## Topology and final VM count

The registry proof prints `LAB TOPOLOGY` before boot:

```text
operator: Docker container shirudo-poc (not a target VM)
registry: local OCI fixture inside the same container (not a separate VM)
target VMs: 1 or 2 (poc-registry-*)
target agent: none; each target runs bpm install/uninstall
VM count at end: 0 (cleaned); registry stopped
```

At the end, `FINAL LAB STATE` confirms the actual result. With
`--keep-vm`/`--keep-registry`, the counts are different; read the final block,
not the initial intent.

## Reading the output

The registry log is divided into labelled sections so it does not read as one
mixed stream:

| Banner | What it means |
|---|---|
| `REGISTRY E2E: signed package through OCI` | The purpose and success condition |
| `STEP 1/4: build and sign the package` | Operator-side `.bee` build |
| `STEP 2/4: push package and signed index` | Registry publish |
| `STEP 3/4: targets pull from the registry` | Per-target pull proof starts |
| `REGISTRY TARGET: <name>` | Which VM is being tested |
| `RESULT: before=... installed=... uninstalled=... tpm=...` | One-line outcome |
| `STEP 4/4: summary` | Final matrix |

The `what this test does`, `what success looks like`, and `important limit`
lines at the top are the plain-language contract. A normal reader can follow
those five sections without reading the QEMU/boot lines above them.

## What it proves

```text
operator/container
  build + sign package
        │ bpm push
        ▼
lab OCI registry (127.0.0.1:5055)
        │ target pull
        ▼
target VM: bpm install → signed loader → enforce → TPM
```

For each target:

1. the vulnerable path is reachable before install;
2. `bpm install` pulls the package from the registry;
3. the signed loader is accepted and the load is measured;
4. the reproducer is `BLOCKED` and the probe is `SPLICE_BLOCKED`;
5. `bpm uninstall` unloads and the original state returns;
6. TPM evidence verifies with `verdict: ok`.

## Commands

```bash
make e2e-registry                    # two targets
make e2e-registry REGISTRY_VM_COUNT=1
make e2e-registry REGISTRY_VM_COUNT=3

make registry-up                     # start the fixture
make registry-status
make registry-down
```

`REGISTRY_PORT` defaults to `5055`.

## What is pushed

The operator builds a `.bee` package with `bpm build`, then:

```text
bpm push <package>.bee oci://127.0.0.1:5055/shirudo/<package> --new-index
```

The registry then contains:

- the package manifest and `.bee` layer;
- the package certificate referrer;
- the signed repository index at `shirudo/bpm-index:stable`;
- the package tag `<package>:1.0.0`.

The target installs with:

```text
bpm install oci://10.0.2.2:5055/shirudo/<package>:1.0.0
```

`10.0.2.2` is QEMU user-networking's host gateway. The registry fixture runs in
the lab container and binds port `5055`; the host port is not published.

## What this does **not** test

- **Signed index subscription in this proof.** The target uses a direct tag
  install, not `bpm repo update` plus repository configuration. The signed index
  is pushed and served, but this target does not consume it. A production target
  gets its repository definitions and index certificate from a signed config
  image. The separate `make e2e-registry-index` proof covers that path on one
  target; fleet-scale subscription is still outside the lab.
- **TLS or authentication.** The fixture is HTTP without auth. Production
  registries need HTTPS/TLS, auth, and target pull credentials.
- **Upgrade timers.** The script runs `bpm install`/`bpm uninstall` by hand; it
  does not wait for `shirudo-bpm-repo-update.timer`.
- **A production registry.** The fixture stores files in `results/registry` and
  is not Harbor, Distribution, or a cloud registry.
- **A physical TPM or production UKI.** The target still uses `swtpm` and the
  test kernel.

The limitation is deliberate: it isolates the **OCI pull** path without
pretending the signed-index/subscription path is covered.

## Evidence

| Path | Contents |
|---|---|
| `results/registry-summary.txt` | Overall pass, VM count, registry, package, payload |
| `results/registry-package.bee` | Signed package pushed to the registry |
| `results/registry-payload.txt` | Payload digest from the package |
| `results/registry/<vm>-ev.json` | TPM evidence per target |
| `results/registry/<vm>-verify.txt` | Offline verification, `verdict: ok` |
| `results/registry/` | Registry storage tree (fixture) |
| `results/registry.log` | Registry request log |

## Why direct tag install is used here

The current lab target boots with an active signed config image. Repository
definitions and repository certificates are inputs to that image, and the
target refuses local changes while an image is active `[docs]`. Building a new
config image with the lab registry repository would test the subscription path,
but it is a separate change.

The direct tag install still exercises:

- OCI manifest/blob pull;
- package certificate/digest checks;
- signed loader and kernel admission;
- TPM measurement;
- uninstall/rollback.

That is enough to prove the registry transport and target pull. The signed
index path is covered separately by
[Signed-index delivery E2E](registry-index.md), on one target and one
repository.

For the fail-closed counterpart, see
[Registry negative tests](registry-negative.md): rogue signer, tampered package,
and wrong unload. For HTTPS and Basic auth, see
[Registry TLS and Basic auth](registry-tls.md).

## Source

- Upstream registry fixture: `testing/helper/test-oci-registry.py`
- [OCI registries](https://docs.shirudo.dev/concepts/background/oci.html)
- [Deliver packages](https://docs.shirudo.dev/operate/run/deliver-packages.html)
- [Publish a package](https://docs.shirudo.dev/upatches/publish/publishing.html)
- [Verification](verification.md)
