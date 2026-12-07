# Goal alignment review — 2026-12-06

## Question

Does the current lab—including the V2 signed-index delivery and the layered
documentation—still match the repository's stated target and audience?

This is a goal review, not a production-readiness claim.

## Stated target, from the repo

`README.md` says the project is a reproducible, Docker-based lab for Shirudo:
a disposable bpf-next target, a signed upatch, a CVE-2026-31431 mitigation, and
operator-side TPM verification. It explicitly says the project is a test
environment, not a production deployment guide. `[repo]`

The purpose section says it should:

- show signed load, block, unload, and TPM evidence;
- show the lab delivery styles;
- document trust boundaries, setup, limits, and roles so the result is
  understandable without a cybersecurity background.

The non-goals are a production deployment, fleet manager, control plane, fork,
certification, or a claim that a signature makes a shield correct. `[repo]`

`docs/start-here.md` defines the core audience and the four-command path:
`bootstrap` → `image` → `up` → `e2e`. `[repo]`

## Alignment matrix

| Goal | Evidence | Verdict |
|---|---|---|
| Reproducible signed load/block/unload | core `e2e` PASS; `before=SAFE -> loaded=BLOCKED -> unloaded=SAFE -> tpm=ok` | aligned |
| Direct lab delivery | `e2e-multi` over 9p; 2 targets PASS | aligned |
| OCI delivery | `e2e-registry`; direct tag; 2 targets PASS | aligned |
| HTTPS/Basic auth | `e2e-registry-tls`; no-auth and wrong-CA refused | aligned |
| Signed repository index + timer | `e2e-registry-index`; 1.0.0 -> 1.1.0; tampered index refused; TPM ok | aligned |
| Understandable to non-cybersec SWE | four-command core; `docs/choose-your-path.md`; `docs/signed-index.md` package-manager analogy; `docs/expectations.md` boundary | aligned, with the usual reading effort |
| Honest limits | `docs/registry-index.md` limits; verification not-proven list; gap analysis | aligned |
| Not production/fleet | README non-goals; TLS/index docs say lab-only; no production keys | aligned by design |

## What changed in V2

- Added an optional signed-index proof; the core path is still four commands.
- Added extraction/verified config image activation, repository definition,
  signed-index update, install by repository name, timer/service upgrade,
  tampered-index refusal, uninstall, and TPM verification.
- Added a goal router and a concept page; advanced proof is not presented as
  required.
- Made 1.1.0 a real new payload, not a metadata-only rebuild.
- Corrupts the layers the current `stable` index references, not an arbitrary
  stale blob.
- Added regression evidence for the older proofs.

## Finding and fix

The README purpose still said “two delivery styles” after V2 added TLS and
signed-index delivery. That was stale relative to the new proofs. It now names
the lab delivery styles without claiming a production registry or fleet.

No other goal-level mismatch was found: the added capability is optional,
documented with limits, and does not change the core contract or the
non-goals.

## Docs freshness audit

After V2, several pages still described signed-index subscription as absent
rather than as a separate proof. Fixed:

- `docs/expectations.md`;
- `docs/setup-and-scaling.md`;
- `docs/architecture.md`;
- `docs/use-cases-and-security-boundaries.md`;
- `docs/multi-vm-poc.md`;
- `docs/faq.md`;
- `docs/registry-e2e.md`;
- `docs/reading-the-e2e-log.md`;
- `docs/agent-authoring.md`;
- `docs/using-shirudo.md`;
- `docs/verification.md`;
- `docs/start-here.md`;
- `examples/expected-output.md`.

The wording now distinguishes:

- the direct-tag proof, which does **not** consume a signed index;
- the separate `e2e-registry-index` proof, which does, on one target;
- multi-target/fleet subscription, which is still out of scope.

`README.md` also no longer says “two delivery styles”.

The required-file lists in `scripts/lint.sh` and `scripts/docs-check.sh` include
the new pages. `make docs-check`, `make lint`, and `make test-cli` pass. A
future semantic change still requires a human/agent update; the link checker
cannot detect a stale claim.

## What remains out of scope

- upatch-tree subscription and tree sync;
- bearer/OIDC, mTLS, certificate-expiry variants;
- physical TPM, production UKI, Secure Boot;
- multi-arch, hosted KVM CI, fleet collector/SIEM.

These are deliberate boundaries. They do not block the stated lab goal.

## Sources

Local:

- `README.md` — purpose, non-goals, audience.
- `docs/start-here.md` — four-command core.
- `docs/choose-your-path.md` — optional paths.
- `docs/signed-index.md`, `docs/registry-index.md` — concept and proof limits.
- `docs/expectations.md`, `docs/verification.md` — non-guarantees.
- `spec/capability-map.md`, `spec/SPEC-audience-layering.md`,
  `spec/SPEC-signed-index-delivery.md` — approved V2 scope.
- `lab/2026-12-06-signed-index-e2e.md`,
  `lab/2026-12-06-v2-regression.md` — run evidence.

Upstream, pinned `4973f9b`:

- `Documentation/operate/run/deliver-packages.rst` — repository definitions,
  `bpm repo update`, `bpm upgrade`, timer.
- `Documentation/operate/deploy/boot-integration.rst` — signed config image and
  `shirudo image update`.
- `Documentation/operate/plan/system-requirements.rst` — TPM/architecture
  boundaries.

## Verdict

**Aligned with the stated lab target for the V2 scope.** It is a richer lab,
not a production claim. The remaining gaps are outside the repo's stated
non-goals or require dedicated hardware/runners.
