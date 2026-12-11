# Registry negative tests: what must be refused

The happy-path [registry proof](registry-e2e.md) shows that a correctly signed
package can be pulled and loaded. This page covers the opposite question:

> When the package, the signer, or the unload directive is wrong, does the
> target refuse it and stay unchanged?

The lab answer is: **yes, for the three cases exercised here** `[repo]`.

```bash
make e2e-registry-negative
# or
bash shirudo-lab e2e-registry-negative
```

This proof uses one disposable target VM and the same local OCI fixture as the
positive registry proof. It is still a lab, not a production admission test.

## The negative matrix

| Case | What is wrong | Expected target behavior | Observed in this lab |
|---|---|---|---|
| Untrusted signer | Package was built and signed with a rogue ML-DSA-87 key | Refuse install; load nothing | `bpm install: Key was rejected by service`; `upatch list` empty `[repo]` |
| Tampered package | A package blob was changed after push | Refuse install; load nothing | `bpm install: Key was rejected by service`; `upatch list` empty `[repo]` |
| Wrong unload | A validly signed unload names a different payload digest | Refuse unload; keep the shield loaded | `payload_mismatch`; reproducer still `BLOCKED` `[repo]` |
| Recovery | The good package is installed after the refusals | Load, block, uninstall, restore, TPM verifies | `BLOCKED` -> `SAFE`; `verdict: ok` `[repo]` |

The two install failures both surface the same `bpm` diagnostic. That is the
observed behavior, not a claim that both failures happen at the same internal
check. The tampered blob is corrupted after the manifest and index are signed,
so the target is expected to reject it before any load; the exact error string
is generic. `[inference]`

## Why the refusals matter

A signed loader is only useful if the target rejects everything else. The test
checks three independent properties:

1. **Trust is not bypassed by a different signer.** The rogue package has a
   valid signature from a key the target does not trust.
2. **Content is not accepted after mutation.** The tampered package is pushed
   under the same name but its blob no longer matches what was signed.
3. **Unload is bound to the loaded payload.** A signed unload for a different
   digest cannot remove the active shield.

After each refusal, `shirudo-runtime upatch list --json` must show no loaded
upatch. That is the difference between "the command failed" and "the target
stayed in the safe state." `[repo]`

## What the log shows

The proof prints the usual section banners:

```text
REGISTRY NEGATIVE E2E: fail-closed admission
LAB TOPOLOGY
STEP 1/5: build trusted, rogue, and tampered artifacts
STEP 2/5: push trusted, tampered, and rogue packages
STEP 3/5: target baseline and negative installs
NEGATIVE 1/3: untrusted signer is refused
NEGATIVE 2/3: tampered package is refused
STEP 4/5: good install, wrong unload, recovery
NEGATIVE 3/3: wrong unload payload is refused
STEP 5/5: TPM evidence and summary
FINAL LAB STATE
```

The per-target result is:

```text
before=SAFE
  -> good_install=BLOCKED/SPLICE_BLOCKED
  -> wrong_unload=refused/still_blocked
  -> uninstalled=SAFE
  -> tpm=ok
```

## Evidence files

After a pass:

| Path | Meaning |
|---|---|
| `results/registry-negative-summary.txt` | One-line PASS and the negative matrix |
| `results/registry-negative/rogue-install.txt` | Exact refusal from the untrusted signer |
| `results/registry-negative/tampered-install.txt` | Exact refusal from the tampered package |
| `results/registry-negative/wrong-unload.txt` | Exact `payload_mismatch` refusal |
| `results/registry-negative/predict.txt` | Predicted TPM chain for the good load/unload |
| `results/registry-negative/verify.txt` | TPM verification result |
| `results/registry-negative/ev.json` | Attestation evidence from the target |

`src/` and `results/` are local and gitignored. The summary is the portable
record; the raw files are for debugging.

## What this does not prove

- **Signed-index subscription.** The target installs by direct OCI tag. It does
  not run `bpm repo update` or a repository-sync timer. That path needs a signed
  config image with a repository definition, and is deferred.
- **TLS or registry authentication.** Covered separately by [`registry-tls`](registry-tls.md).
- **A production key hierarchy.** The rogue key is a throwaway test key; the
  trusted key is the lab key, not a production key.
- **Every possible tamper location.** One package blob is corrupted. Manifest,
  index, certificate-chain, and rollback cases need their own tests.
- **A guarantee about a different Shirudo version.** The behavior is observed at
  the pinned upstream revision used by this lab.

Those boundaries are deliberate. A passing negative test is evidence for the
three exercised cases, not a blanket "Shirudo is secure" statement.

## Relationship to the positive proof

Keep the two proofs separate:

| Proof | Question |
|---|---|
| [`registry-e2e`](registry-e2e.md) | Can a trusted package be delivered and loaded? |
| `registry-negative` | Are untrusted, mutated, and mismatched artifacts refused? |
| [`registry-tls`](registry-tls.md) | Does HTTPS/auth work, and are auth/TLS failures refused? |

A delivery failure and an enforcement failure look similar in a log. Running
them separately makes it clear which one broke. `[inference]`

## Reproduce and clean up

```bash
bash shirudo-lab e2e-registry-negative
bash shirudo-lab e2e-registry-negative --keep-vm --keep-registry
bash shirudo-lab e2e-registry-negative --vm-name my-negative --port 5056
```

Default behavior stops the registry and cleans the target VM. The log ends with
`FINAL LAB STATE`, which is the authoritative VM count.

## Sources

- Lab script: [`scripts/e2e-registry-negative.sh`](https://github.com/momokii/shirudo-poc/blob/main/scripts/e2e-registry-negative.sh) `[repo]`
- Positive registry proof: [`docs/registry-e2e.md`](registry-e2e.md) `[repo]`
- Upstream test VM and registry fixture: pinned checkout `4973f9b` `[repo]`
