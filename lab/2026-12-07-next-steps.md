# What to do after V2 — 2026-12-07

## Question

The lab now covers the core proof, fail-closed admission, direct OCI delivery,
TLS/Basic auth, and one-target signed-index delivery. What is the next useful
step, and what should deliberately wait?

This is a planning note, not an implementation claim.

## State of the lab

Covered and verified:

- core signed load/block/unload + TPM;
- multi-VM 9p delivery;
- direct OCI tag pull;
- rogue signer, tampered package, wrong unload refusal;
- HTTPS + Basic auth and refusal cases;
- signed config image, signed index, install by repository name, timer/service
  upgrade, tampered-index refusal;
- CLI help, runtime orientation, and layered docs.

Evidence: `lab/2026-12-06-v2-regression.md`,
`lab/2026-12-06-signed-index-e2e.md`, and the current CI run.

The repo goal remains a reproducible lab for engineeers without a security
background, not a production deployment. `[repo]`

## Candidate next steps

| Candidate | Value | Cost | Audience fit | Recommendation |
|---|---|---|---|---|
| Trusted-signer package with valid signature over altered content | High: teaches “signature proves **who**, not **intent**” | Small | High | **Do next** |
| Index replay / rollback / downgrade behavior | High: closes the adversarial delivery story | Medium | Medium–high | **Do next** |
| Upatch-tree subscription and `tree sync` | High for deployment realism; completes the delivery model | Large | Advanced | After the two above |
| Consolidate proof metadata and CLI tests | Maintainability; prevents help/log/docs drift | Small | Maintainer | Parallel |
| Physical TPM / UKI / Secure Boot | High credibility, but needs dedicated hardware | Blocked here | Low access | Defer |
| Multi-arch / hosted KVM CI / fleet collector | Real, but separate platform work | Large | Low for first-time readers | Defer |

## Why the trusted-signer case is next

The current negative proof covers an **untrusted** key and a **mutated blob**.
It does not cover the harder lesson:

> A package can carry a valid signature from a trusted key and still not be the
> shield the operator intended.

The upstream security model says delivered content is authentic, while a
registry can withhold and replay signed content. `[repo]`
`Documentation/security/security-model.rst` also lists registry
withholding/replay as a residual risk, not something the signature prevents.

A lab case should:

1. build a package with the trusted key but a harmless, different upatch
   payload;
2. install it;
3. show that the signature is accepted because the key is trusted;
4. prove the **policy boundary**, not a cryptographic bypass;
5. document that “signed” is not “approved for this purpose”.

This is a small change and directly improves security literacy. It must not be
written as “the target should refuse it”; the expected result is acceptance,
which is the lesson.

## Why replay/rollback follows

The upstream threat model’s R8 says:

- a registry or network adversary can withhold any content and serve an older,
  validly signed index or package;
- the target keeps the last index that verifies;
- indexes are not ordered and are not bound to the serving registry;
- `bpm list` shows the target’s own state, and repository update is not
  measured. `[repo]`

That is a real limitation, and the lab currently does not show it. A focused
negative/behaviour proof should:

1. publish 1.0.0 and 1.1.0;
2. let the target reach 1.1.0;
3. replay the old 1.0.0 index;
4. observe whether the target accepts the old index and whether it downgrades;
5. assert the documented behavior, not an imagined refusal;
6. record the limit in `docs/expectations.md` and `docs/registry-index.md`.

This is more subtle than “tampered index rejected”. It teaches **replay vs
tamper**, which are different attacks.

## Why the upatch tree comes after that

The tree is the remaining delivery model in the upstream docs:

- a signed, ordered list of `add`/`delete` operations;
- selectors for kernel release, build ID, architecture, config, and node labels;
- `bpm tree sync --dry-run` and `shirudo-bpm-tree-sync.timer`;
- `add` and `delete` are measured. `[repo]`

It is valuable, but it is a larger change: a tree publication, a config-image
subscription, selectors, and a tree-specific E2E. It is also one layer further
from the core “does the shield block the attack?” question. Do it when the goal
shifts from “rich PoC” to “delivery model completeness”.

## Maintainability work that should run in parallel

These are improvements, not blockers:

1. **Single source of proof metadata** — help text, runtime banner, and docs
   currently repeat what/expected/not-proved facts. One table would reduce drift.
2. **CLI tests for every proof** — assert each `help <proof>` and banner, not
   only the core/index cases.
3. **Shared registry helpers** — cleanup and package-build blocks repeat across
   registry scripts.
4. **Docs freshness** — the same-batch rule is now in `AGENTS.md`; a semantic
   claim checker is not practical, so review remains necessary.

## What not to do next

- Do not add mTLS, bearer/OIDC, certificate-expiry variants, or multi-arch just
  to make the feature list longer. They do not serve the stated first-time
  audience.
- Do not claim physical TPM, production UKI, Secure Boot, or fleet readiness
  from this lab.
- Do not turn the tree into the first proof; keep the four-command core.

## Are there any remaining needs?

For the stated goal—a reproducible PoC/lab for engineers without a security
background—there is **no blocking feature need**. The core, fail-closed,
delivery, TLS/auth, signed-index, gateway, and case-documentation paths are
covered, and the last change did not alter proof logic.

There are still **maintenance needs**, regardless of scope:

- run the E2E set again when a proof, script, or target configuration changes;
- keep docs, `case-info`, README tables, and `examples/expected-output.md` in
  the same change;
- keep the upstream pin and fixture assumptions reviewed;
- keep the duplicated registry cleanup/package-build code from drifting.

There are **conditional needs** only if the goal changes:

- supply-chain semantics: trusted-signer intent + index replay/rollback;
- deployment model: upatch tree and tree sync;
- production boot: physical TPM, UKI, Secure Boot;
- platform: arm64, hosted KVM CI, fleet collector.

If none of those conditions applies, adding more features would reduce the
learning value rather than increase it. The repo is already rich enough for its
current audience; the next useful work is either **maintenance** or a deliberate
scope change, not “more commands”.

## Recommended order

1. **Trusted-signer intent boundary** (small).
2. **Index replay/rollback behaviour** (medium).
3. **Maintainability pass**: metadata source, all-proof CLI tests, shared
   helpers.
4. **Upatch-tree subscription** only if deployment-model realism is the next
   product goal.
5. Hardware/CI/multi-arch work only on a dedicated host or runner.

## Sources

Local:

- `README.md` — purpose, audience, non-goals.
- `lab/2026-12-04-gap-analysis.md` — current gaps.
- `lab/2026-12-05-remaining-gap-feasibility.md` — implementation feasibility.
- `lab/2026-12-06-v2-regression.md` — verified proof set.
- `spec/SPEC-signed-index-delivery.md` — current delivery scope.
- `docs/registry-index.md`, `docs/expectations.md` — current limits.

Upstream, pinned `4973f9b`:

- `Documentation/operate/run/deliver-packages.rst` — upgrades, rollback
  behavior, tree sync and selectors.
- `Documentation/security/security-model.rst` — delivery authenticity and the
  registry withholding/replay residual risk.
- `Documentation/security/threat-model.rst` — R8 registry withholding/replay.
- `Documentation/operate/maintain/keys.rst` — older configs are not locally
  rollback-protected.
