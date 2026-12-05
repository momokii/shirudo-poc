# Spec Delta: registry negative tests — V1

Status: implemented

## Objective

Prove the registry admission path is **fail-closed**, not just successful on the
happy path. The current `e2e-registry` proves a correctly signed package loads;
this delta adds the cases that must be refused.

## Current behavior

`e2e-registry` builds a trusted `.bee`, pushes it to the local OCI fixture, and
installs it by direct OCI tag. It asserts the positive result only.

## New behavior

One disposable target VM, one local registry fixture, four negative checks:

1. **Untrusted signer** — a package built with a rogue ML-DSA key is refused by
   `bpm install`; no upatch is loaded.
2. **Tampered package** — a pushed package blob is modified; `bpm install`
   refuses the digest/signature; no upatch is loaded.
3. **Wrong unload directive** — after a good install, an unload signed with the
   wrong payload digest is refused; the shield remains active.
4. **Recovery** — after all refusals, the good package installs, blocks the
   reproducer, uninstalls, restores the before state, and TPM evidence verifies.

## Success criteria

- Every negative install exits non-zero and does not add a loaded upatch.
- The wrong unload exits non-zero and leaves `BLOCKED`/`SPLICE_BLOCKED` active.
- The good package still installs after the failures.
- TPM evidence predicts only the good load/unload events and verifies `ok`.
- No assertion is weakened.

## Boundaries

- Always: use the existing local registry fixture; use throwaway keys; clean up.
- Ask first: changing the registry fixture, target image, or kernel.
- Never: accept a negative case as a pass; use a production key; hide a failure.

## Out of scope (deferred)

- Signed-index subscription (`bpm repo update`/timer); needs a signed config
  image with repository definitions.
- TLS/auth registry; needs a TLS/auth proxy and target CA/auth setup.
- Physical TPM, production UKI/Secure Boot, multi-arch, fleet operations,
  hosted KVM CI; not available in this environment.

## Open questions

None; the negative behavior is determined by the existing signed-load path and
the package/index digest checks.
