# Richness review — 2026-12-05

## Question

Does the current lab, and the proposed remaining work, actually make the PoC
**richer for its stated audience**—engineers who do not know eBPF, LSM, TPM, or
CVE mechanics—or does it only add technical surface area?

## Stated purpose, restated

From `README.md` and `docs/start-here.md` `[repo]`:

- a reproducible signed-upatch proof;
- real evidence, not a slide deck;
- understandable to a SWE without a security background;
- explicit about what the proof does and does not show;
- safe and disposable: a lab VM, not production.

“Rich” therefore means **more understanding and more trustworthy evidence**, not
more protocols or commands.

## Current inventory

- 31 Markdown pages under `docs/` `[repo]`.
- Core path: `bootstrap` → `image` → `up` → `e2e` `[repo]`.
- Optional proofs: multi-VM, direct OCI registry, registry negative, registry
  TLS/Basic auth `[repo]`.
- Existing guardrails: `docs/expectations.md`,
  `docs/use-cases-and-security-boundaries.md`, `docs/verification.md`,
  `docs/start-here.md` `[repo]`.
- Signed-index subscription is documented as missing in
  `lab/2026-12-04-gap-analysis.md`, but the feasibility probe already showed it
  works in this lab `[repo]`.

## Findings

### 1. The lab is already technically deep

The core proof is not a toy `hello world`: it boots a VM, builds and signs an
upatch, runs an unprivileged reproducer, proves `BLOCKED`/`SPLICE_BLOCKED`,
unloads, and verifies TPM evidence `[repo]`.

Adding more protocols will not fix the main risk. At this point the main risk is
**entry-point overload**: a new reader sees many proofs and security terms
before they have a reason to care about them. `[inference]`

### 2. Negative tests are the best kind of richness

The negative registry proof makes the security model concrete:

- a rogue key is refused;
- a tampered package is refused;
- a wrong unload is refused while the shield stays on;
- the good package still works.

That is a teachable contrast—**success vs refusal**—not another acronym. It is
valuable for the non-cybersec audience because the concept is “wrong key / wrong
file must not get in”, which maps to things SWEs already know. `[inference]`

### 3. Signed-index is the highest-value missing concept

A repository index is close to concepts a SWE already uses: `apt`, npm, pip,
container registries. The upstream model is:

- repository definition and certificate live in the signed config image;
- `bpm repo update` verifies and caches the signed index;
- `bpm install <source>/<package>` installs from that index;
- the timer runs `repo update` and `upgrade` about once a minute `[repo]`.

The feasibility probe confirmed the whole path in this lab: signed config image,
`image update`, `repo update`, `bpm install` by repository name, timer service,
and 1.0.0 → 1.1.0 upgrade `[repo]`.

This is worth adding **as an advanced track**, because it explains how a target
can receive a new signed shield without a human copying a file. It should not be
the first command a new reader runs. `[inference]`

### 4. Most other gaps do not enrich this audience

| Gap | Audience value | Why |
|---|---|---|
| mTLS/client certificates | Low | Infrastructure detail; no documented target client-cert knob `[repo]` |
| Certificate expiry/hostname mismatch | Low | Edge cases; useful to security reviewers, not first-time readers |
| Multi-arch | Low | Maintainer/portability concern; not a Shirudo concept |
| Hosted KVM CI | Low | Repo operations, not the lab's story |
| Fleet collector/SIEM | Low–medium | Operator concern; needs multi-host context |
| Physical TPM/Secure Boot | High concept, low access | Credibility, but cannot be run on this host safely |

These can exist as **boundary notes** without becoming interactive proofs.

### 5. The current navigation is close, but not layered enough

`docs/start-here.md` has a good four-command core. Its “Next steps” section then
adds multi-VM, registry, negative, TLS/auth, cases, and concepts in one list
`[repo]`. That is useful reference material, but it does not tell a reader:
“choose this based on what you want to understand.”

The README feature table is now ten rows long `[repo]`. For a first-time reader,
that reads as a feature inventory rather than a guided story. `[inference]`

## Recommendation

Make the next version **rich but layered**, not broader:

1. **Keep the core path unchanged** (four commands).
2. **Keep negative tests** as the main “fail-closed” lesson.
3. **Add signed-index as an advanced proof**, with a short concept page using
   the package-manager analogy.
4. **Add a “choose your goal” navigation page** that routes readers by intent.
5. **Do not add** mTLS, multi-arch, hosted CI, fleet collector, or physical
   TPM/Secure Boot as interactive lab work.

## Sources

Local repo:

- `README.md` — audience and feature inventory.
- `docs/start-here.md` — core path and next steps.
- `docs/expectations.md` — what a passing proof does and does not support.
- `lab/2026-12-05-remaining-gap-feasibility.md` — signed-index probe and host
  limits.
- `lab/2026-12-04-gap-analysis.md` — remaining gaps.

Upstream, pinned `4973f9b`:

- `Documentation/operate/run/deliver-packages.rst` — repository definitions,
  `bpm repo update`, `bpm upgrade`, timer behavior.
- `Documentation/operate/deploy/boot-integration.rst` — config image build and
  `shirudo image update`.
- `Documentation/operate/plan/scalability.rst` — per-target timer request model.
- `Documentation/operate/plan/system-requirements.rst` — TPM 2.0, `/dev/tpmrm0`,
  and arm64.

## What this review does not do

It does not claim that adding signed-index makes the PoC “complete” in a
production sense. It does not turn the lab into a fleet, a Secure Boot test, or
a multi-architecture matrix. It only picks the next layer that is both
technically real and teachable to the stated audience.
