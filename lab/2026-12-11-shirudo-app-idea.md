# Building an application with Shirudo as the core

Snapshot: **2026-12-11**.

## Assumption

“Application” could mean several very different products. This note evaluates
three shapes:

1. an **authoring/testing studio** around Shirudo;
2. a **fleet/control-plane product**;
3. a **managed CVE-mitigation service**.

They have very different risk profiles.

## What Shirudo actually is

Shirudo is a **BPF-based Linux security platform**, not an SDK or a web
application framework. `[repo]`

Important product facts:

- targets run **no daemon and listen on no socket**; every operation is a
  one-shot command or a systemd timer; `[docs]`
- delivery is **pull-based**: targets pull packages/indexes/tree from OCI
  registries; there is **no push channel** and **no fleet state** in Shirudo; `[docs]`
- one Shirudo instance runs per host; `[docs]`
- targets need a kernel with the signed-loader ABI and Shirudo's patches, plus
  TPM 2.0; there is no compatibility mode for an older kernel; `[docs]`
- the project is **pre-release**, with no stable release or compatibility
  promise. `[docs]`

So an application cannot simply “embed Shirudo” like a library in a normal app.
It must integrate with a kernel-level target and an operator workflow.

## Product shape 1 — Authoring / testing studio

**What it is:** a local-first or web app that helps an operator:

- import a BPF source or CVE context;
- compile and sign with Shirudo's CLI;
- run the lab E2E on a disposable VM;
- show before/after/TPM evidence;
- produce a signed package and index;
- record approvals and provenance.

**Verdict: strongest starting point.** `[inference]`

Why:

- it sits on the **operator side**, which is where Shirudo expects tooling;
- it does not add a target daemon or open port;
- it can use this repo's E2E harness as the validation layer;
- it is useful even while Shirudo is pre-release;
- it can pin an exact Shirudo commit/build instead of depending on a stable API.

The product is not “Shirudo” itself; it is the **workflow around signed kernel
mitigations**.

## Product shape 2 — Fleet/control plane

**What it is:** inventory, config-image generation, key/approval workflow,
registry, canary labels, attestation collection, telemetry, RBAC, audit.

**Verdict: viable later, but much harder.** `[inference]`

Why:

- Shirudo intentionally has no fleet state or push channel; the product must
  add that layer itself; `[docs]`
- targets still pull, so “control” means publishing signed config/index/tree
  and collecting evidence, not sending commands;
- multi-tenant key custody, HSM/KMS, audit, and RBAC are real product work;
- a pre-release dependency is a support and compatibility risk;
- customers would be security/platform teams, not general app developers.

This is a serious product, but it should not be the MVP unless you already have
a design-partner customer with a real fleet.

## Product shape 3 — Managed CVE mitigation service

**What it is:** you author, test, sign, and publish mitigations for customers;
they run targets that pull them.

**Verdict: highest value, highest liability.** `[inference]`

Why:

- the value proposition is strong: a mitigation in the disclosure-to-patch
  window; `[docs]`
- but you own correctness, signing-key custody, SLAs, incident response, and
  legal exposure;
- Shirudo itself is pre-release, so a production SLA is hard to defend;
- the product needs a real test lab, per-customer keys, rollback, attestation,
  and a support organization.

Do not start here unless you have security operations maturity and a customer
who accepts the pre-release risk.

## What not to build

- **A target agent/daemon.** Shirudo deliberately has no daemon and no listening
  socket; adding one changes its attack surface and trust model. `[docs]`
- **A wrapper that hides the kernel requirements.** If the target lacks the
  kernel/TPM, the product cannot make it work by UI alone. `[docs]`
- **A “signature = safe” dashboard.** Signature ≠ correctness; the app must show
  testing, scope, and limits. `[docs]`
- **A production fleet product on floating `main`.** Pin a build and treat
  compatibility as your problem until a stable release exists. `[inference]`

## Product direction: interactive Studio first, fleet control second

The user's stronger interest is the **fleet/control dashboard** (shape 2), but
also wants the **interactive testing** of shape 1. Those are not competing
products; they are two planes of one product:

| Plane | Question it answers | When it is useful |
|---|---|---|
| **Studio / testing** | “Does this upatch do what we think, on a disposable target?” | Before signing and publishing |
| **Fleet / control** | “What is rolled out, where, and what does the evidence say?” | After there is something worth rolling out |

The mistake would be to build the fleet dashboard first. A beautiful rollout UI
that publishes untested signed code is a liability. The Studio is the trust
factory; the fleet view is the distribution and evidence layer. `[inference]`

### Why fleet control is the harder product

Shirudo deliberately has:

- no target daemon and no listening socket; `[docs]`
- pull-based delivery, no push channel, and no fleet state; `[docs]`
- one instance per host; `[docs]`
- a pre-release upstream with no stable release or compatibility promise. `[docs]`

So a fleet product cannot “command” targets. It can only:

- publish signed config/index/tree;
- use labels and canaries;
- read telemetry and attestation;
- show state and evidence;
- keep audit and approvals.

That is still valuable, but it is an **evidence and publication control plane**,
not a remote shell.

### Why interactive Studio is the better wedge

It can be built now, with a pinned upstream commit, without claiming production:

- pick a case/CVE;
- start an isolated disposable VM;
- run BEFORE -> LOAD -> AFTER -> UNLOAD -> TPM;
- show logs, phase status, reproducer/probe output, and evidence;
- let the operator inspect the exact result before signing;
- produce a signed package only after review;
- record who approved what.

It uses this repo's lab as the execution harness and turns the proof into a
guided, interactive workflow.

### Product shape: “Shirudo Operations Studio”

One product, two modes:

1. **Lab mode** (MVP): interactive authoring and testing.
2. **Fleet mode** (later): inventory, publish, canary, attestation, telemetry.

Fleet mode is gated on a design partner and, ideally, a stable upstream release.

### Interactive testing dashboard: what “interactive” should mean

Safe interactive controls:

- choose case, target kernel, and upatch;
- run/stop a disposable VM;
- step through phases;
- stream logs and status;
- show `SAFE`/`BROKEN`, `BLOCKED`, `SPLICE_*`, `tpm=ok`;
- inspect TPM evidence and the expected chain;
- compare before/after;
- sign/package only after an explicit approval;
- keep an immutable run record.

Avoid:

- an unrestricted root shell on the host;
- a target that outlives the test by default;
- silently treating a passing lab run as production approval;
- running arbitrary user code outside an isolated VM.

### Fleet dashboard: what it must not pretend

- It cannot push a command to a target; targets pull.
- It cannot make a target meet the kernel/TPM requirements.
- It cannot verify “the mitigation is correct”; it can show what was tested,
  signed, published, and attested.
- It cannot make a pre-release upstream production-supported.

### Suggested build order

1. **Studio MVP**: case catalog, isolated VM run, interactive phases, evidence,
   approval, signed artifact.
2. **Registry/index publishing**: packages, signed index, config image.
3. **Read-only fleet inventory**: targets, labels, versions, attestation,
   telemetry.
4. **Canary/rollout publication**: labels/tree, staged signed releases.
5. **Multi-tenant SaaS/control plane** only with a design partner and stable
   upstream support.

### Business and architecture cautions

- Buyers are security/platform teams, not general app developers.
- Key custody (HSM/KMS) and audit are part of the product, not an afterthought.
- The app itself becomes a high-value target: isolate test workers, least
  privilege, no Docker socket exposure, per-tenant separation.
- Pin Shirudo; build an adapter layer around its CLI; do not depend on a stable
  API that does not exist yet.
- BSD-2-Clause permits commercial use with obligations, but branding and
  affiliation still need legal review. `[repo]`

## Recommended MVP

**A local-first “Upatch Studio” with an interactive testing dashboard**:

1. import a BPF source / CVE description;
2. build and sign with a pinned Shirudo checkout;
3. run this repo's `bash shirudo-lab e2e` (or the relevant proof);
4. display the evidence and the exact limits;
5. export a package + index;
6. keep an audit record of who approved what.

No target daemon. No fleet control. No production claim.

That MVP validates the real product question:

> Do operators want a guided, evidence-producing workflow for signed kernel
> mitigations?

If yes, the next layer is registry/index publishing and attestation
verification; fleet/control-plane comes after a stable upstream release or a
design partner.

## Architecture constraints

- **Operator side:** authoring, signing, approval, registry, attestation,
  telemetry.
- **Target side:** one-shot commands/timers only; no inbound socket.
- **Delivery:** OCI, signed config/index/tree; target pulls.
- **Keys:** operator signing key is the trust anchor; plan HSM/KMS and audit.
- **Kernel:** pin the exact kernel/ABI; do not assume mainline compatibility.
- **TPM:** hardware TPM for production; software TPM only for tests.
- **License:** upstream is BSD-2-Clause; commercial use is permitted with the
  license obligations, but branding/affiliation still needs legal review. `[repo]`

## Risks

| Risk | Impact |
|---|---|
| Pre-release upstream | Breaking changes, no support, no compatibility promise |
| Kernel/TPM requirements | Many targets cannot run it |
| Signature ≠ correctness | A signed bad upatch is still bad |
| Key compromise | Total trust failure |
| Registry replay | Old vulnerable bytes can be served |
| Root/kernel compromise | Bypasses enforcement |
| Liability | A mitigation can break workloads or miss an attack |
| Support | Security product expectations are high |

## My recommendation

**Build the operator-side authoring/testing product first.**

Do **not** start with a production fleet/control plane or a managed service
unless you have:

- a design partner;
- security operations maturity;
- key custody/HSM;
- a real test lab;
- acceptance that upstream is pre-release.

The strongest idea is not “an app that runs Shirudo”. It is:

> **A product that makes signed kernel mitigations testable, reviewable,
> signable, and auditable—while keeping Shirudo's no-daemon, pull-based model.**

## Sources

Primary:

- [Shirudo README](https://github.com/shirudo-dev/shirudo) — platform,
  pre-release, pull-based, no daemon.
- [FAQ](https://docs.shirudo.dev/start/faq.html) — no daemon/open port,
  production status, root limits, upgrade relationship.
- [Operator and target](https://docs.shirudo.dev/concepts/operator-and-target.html)
  — one-shot commands, pull model.
- [Scalability](https://docs.shirudo.dev/operate/plan/scalability.html) — no
  fleet state, no push channel, per-target timers.
- [System requirements](https://docs.shirudo.dev/operate/plan/system-requirements.html)
  — kernel ABI, TPM, architectures.
- [Versions and compatibility](https://docs.shirudo.dev/reference/versions.html)
  — no release/compatibility promise.
- Upstream `LICENSE` — BSD-2-Clause. `[repo]`

Local:

- `lab/2026-12-11-shirudo-status-boundaries.md`
- `lab/2026-12-11-shirudo-validity.md`
- `docs/expectations.md`
