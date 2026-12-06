# Spec: Signed-index delivery — V1

Status: implemented

## Objective

Add the next real Shirudo delivery layer without changing the core `e2e`
contract: a target receives repository configuration in a signed config image,
verifies a signed index, installs by repository name, upgrades through the
repository timer, and refuses a tampered index.

The proof is advanced/optional. It must be explainable with a package-manager
analogy.

## Commands

```bash
./shirudo-lab e2e-registry-index
make e2e-registry-index
```

Options:

```text
--vm-name NAME      target VM (default poc-index)
--port PORT         HTTP fixture port (default 5055)
--keep-vm           keep the VM
--keep-registry     keep the fixture
```

## Structure

- `scripts/e2e-registry-index.sh` — the proof.
- `docs/signed-index.md` — concept page, apt/npm analogy, what it proves.
- `docs/registry-index.md` — exact cases, log, evidence, limits.
- `Makefile`, `shirudo-lab` — command mapping.
- `docs/choose-your-path.md` — route advanced readers here.
- `lab/2026-12-06-signed-index-e2e.md` — lab record after a passing run.

## Testing strategy

One disposable target and the local OCI fixture:

1. build/push package 1.0.0 and its signed index;
2. build and verify a signed config image with the repository definition and
   repository certificate;
3. activate it with `image update`, check `image status` consistent;
4. `bpm repo update`, `bpm install <source>/<package>`, block and probe;
5. push 1.1.0, run the repository service/timer, check version 1.1.0;
6. corrupt the index blob, prove `bpm repo update` fails and the loaded set is
   unchanged;
7. uninstall, restore the before state, verify TPM evidence.

The proof exits non-zero on any failed assertion.

## Boundaries

- Always: use the test fixture config key/cert already trusted by the lab
  runtime image; use a disposable VM; document host-state transport.
- Ask first: changing the runtime image, target bundle, or fixture keys.
- Never: commit private keys; use production keys; claim a tampered index was
  exercised if only the package was tampered.

## Success criteria

- `e2e-registry-index` PASS with fresh evidence.
- `bpm list` shows source `shirudo` and version transitions.
- A mutated index makes `bpm repo update` fail without changing the loaded set.
- TPM evidence verifies for the tested load/unload sequence.
- All earlier E2E contracts still pass.
- Docs, lint, CLI smoke, and CI pass.

## Out of scope (deferred)

- TLS/auth in this proof (separate `e2e-registry-tls`).
- Bearer/OIDC, mTLS, certificate-expiry variants.
- Production config-key hierarchy.
- Physical TPM, UKI/Secure Boot, multi-arch, fleet, hosted KVM CI.

## Open questions

- If the fixture config key is absent, fail with an explicit prerequisite error
  rather than inventing a trust chain.
