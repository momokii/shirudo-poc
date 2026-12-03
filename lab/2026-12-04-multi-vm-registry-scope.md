# Why `e2e-multi` says “registry: not used”

## Observation

A three-VM `./shirudo-lab e2e-multi --count 3` run ended with:

```text
FINAL LAB STATE
target VMs: 3 running
operator: container shirudo-poc; registry: not used
```

## Answer

That line describes **the delivery path of that proof**, not the product’s
production architecture.

`e2e-multi` deliberately copies the same signed `.upatch` to each QEMU guest
over the 9p share. It isolates the multi-target enforcement proof:

- each target has its own kernel/vTPM;
- the same artifact is loaded on each;
- each target blocks, unloads, and attests independently.

It does not exercise an OCI registry. That is covered by a separate proof:

```bash
./shirudo-lab e2e-registry --targets 3
```

`e2e-registry` builds a signed `.bee`, pushes it to the local OCI fixture, and
has each target install it with `bpm install`. It is still a direct-tag lab
proof; signed-index subscription is not exercised.

## Why separate

- Separating delivery from enforcement makes failures easier to localize.
- The multi-VM target environment does not need a repository config image for
  the 9p proof.
- A production target normally pulls from an OCI registry; that statement is
  about production, not about every lab script.

## What is not tested

- The multi-VM 9p proof does not test OCI delivery.
- The registry proof does not test signed-index subscription or timer upgrade.
- Neither proof is production.

## Sources

- `scripts/e2e-multi.sh` — 9p delivery and final state
- `scripts/e2e-registry.sh` — OCI package delivery
- [Multi-VM E2E](../docs/multi-vm-poc.md)
- [Local OCI registry E2E](../docs/registry-e2e.md)
- [Deliver packages](https://docs.shirudo.dev/operate/run/deliver-packages.html)
