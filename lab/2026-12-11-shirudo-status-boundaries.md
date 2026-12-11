# Shirudo: active? production-ready? what does the VM protect?

Snapshot: **2026-12-11**.

This note separates three questions that are easy to mix:

1. Is the project active?
2. Is it production-ready?
3. What does the lab's VM actually protect, and where does that stop?

## 1. Is Shirudo active?

**Yes, the upstream project is active at this snapshot.** `[repo]`

GitHub API (`shirudo-dev/shirudo`):

- `archived: false`, `disabled: false`;
- `pushed_at: 2026-12-10T21:08:51Z`;
- latest commits on `main` dated 2026-12-10;
- about 2,803 stars and 194 open issues at the snapshot.

The only GitHub release is a **pre-release test kernel**
(`test-kernel-45212180772`, 2026-11-23), not a stable Shirudo software release.
`[repo]`

Being active is not the same as being stable. The official docs say there is
**no shirudo software release**, `main` is the development branch, and no stable
branches are maintained. `[docs]`

## 2. Is it production-ready?

**No.** The official FAQ answers directly:

> “Not yet. shirudo is pre-release and has no stable releases or supported
> release branches, and the architectures are not all at the same stage.”

The upstream README also says “shirudo is pre-release.” `[repo]`
The versions reference says “There is no shirudo software release” and “no
format carries a compatibility promise” until a release. `[docs]`

So:

- **Active development: yes.**
- **Production-supported release: no.**
- **A lab PoC is not evidence of production readiness.**

## 3. Is this an “app” or “future-proof”?

### It is not an app

Shirudo is a **BPF-based security platform** for Linux: signed upatches, a
restricted BPF load path, TPM measurement, and pull-based delivery. `[repo]`
It is not an application firewall, a WAF replacement, or an app framework.

### It is not “future-proof”

No security mechanism is. More concretely, for Shirudo:

- it is pre-release, with no stable compatibility promise; `[docs]`
- targets need the signed-loader ABI and shirudo's kernel patches; `[repo]`
- target architectures are at different stages; `[docs]`
- a signed upatch does **not** mean it works: the signature proves who built
  it, the verifier proves memory safety, attestation proves what loaded, but
  mitigation correctness is the author's job; `[docs]`
- live patches **do not replace** kernel/application upgrades; they cover the
  window until the real fix is installed. `[docs]`

A better description than “future-proof” is:

> A complementary runtime mitigation layer for the window between disclosure
> and the real update.

## 4. What the VM in this lab protects

The PoC boots a **disposable QEMU guest**. Shirudo's enforcement runs inside
that guest kernel. The VM is the target, not a security boundary against the
host. `[repo]`

| Boundary | What the VM proof does | What stops it / what it does not cover |
|---|---|---|
| Guest kernel | A signed BPF LSM upatch refuses the tested AF_ALG splice path | Only the hooks and paths the upatch covers; other variants may bypass it |
| Guest root | Root cannot load unsigned BPF or detach the enforcement without the signing key | Root can run any shirudo command, load any artifact ever signed (including an older vulnerable version), or use a kernel exploit/module signed by a trusted key `[docs]` |
| Host / hypervisor | The guest is disposable and controlled by the lab | A host or hypervisor compromise is outside Shirudo; the host can inspect or modify the guest |
| Boot/TPM | The lab uses `swtpm`, a test kernel, a test key, and no production Secure Boot/UKI | Software TPM and test keys are not hardware-rooted production evidence `[repo]` |
| Supply chain | The lab has signed package/index/tamper tests | A registry can withhold or replay valid signed content; a compromised operator key can sign anything `[docs]` |
| Application | The proof blocks one CVE primitive | It does not prove the application is correct, safe, or free of other bugs |
| Fleet | One or a few lab targets | No fleet scale, HA, rate limits, or production rollout |

### The most important VM-specific limits

1. **It is a guest, not the host.** If the host is compromised, the guest's
   protections do not protect the host or the hypervisor.
2. **It is a software TPM.** `swtpm` is useful for exercising measurement and
   attestation, but it is not a hardware root of trust.
3. **It is a test boot chain.** No production UKI, Secure Boot, or vendor
   firmware validation is proven.
4. **It uses a test signing key.** The trust anchor is a lab fixture.
5. **It tests one primitive.** `BLOCKED`/`SPLICE_BLOCKED` is evidence for that
   path, not a general “the app is secure” result.
6. **The container is privileged.** The lab container is a test harness, not a
   security boundary.

## 5. What the PoC does prove

On the disposable guest, for the tested case:

- a signed upatch is accepted by the kernel;
- the tested reproducer is blocked while it is loaded;
- the path returns after unload;
- TPM evidence verifies against the expected state.

That is a **mechanism proof**. It is not proof of:

- production boot integrity;
- correctness of the shield beyond the tested path;
- safety of every workload;
- fleet operations;
- compatibility with future kernels;
- a stable release.

## Bottom line

- **Active?** Yes, upstream development is active at 2026-12-11. `[repo]`
- **Production-ready?** No; pre-release, no stable release or compatibility
  promise. `[docs]`
- **Future-proof app?** No. It is not an app, and no layer is future-proof.
  It is a complementary runtime mitigation; upgrades remain necessary. `[docs]`
- **VM protection?** It protects the tested path inside the guest kernel; it
  does not protect the host, a compromised kernel, the signing key, or the
  application as a whole. `[repo]`/`[inference]`
- **This repo?** A reproducible PoC and learning lab, not a production
  deployment guide. `[repo]`

## Sources

Primary, official:

- [Shirudo FAQ](https://docs.shirudo.dev/start/faq.html) — production status,
  root limits, upgrade relationship, WAF comparison.
- [Versions and compatibility](https://docs.shirudo.dev/reference/versions.html)
  — no release, no stable branches, no compatibility promise.
- [Security model](https://docs.shirudo.dev/security/security-model.html) —
  adversary and enforcement boundary.
- [System requirements](https://docs.shirudo.dev/operate/plan/system-requirements.html)
  — kernel ABI, TPM 2.0, architecture stages.
- [Deployment checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html)
  — production operations beyond the lab.
- `shirudo-dev/shirudo` GitHub API and README — activity, pre-release status.

Local:

- `README.md` — repo purpose and non-goals.
- `docs/expectations.md` — lab non-guarantees.
- `docs/verification.md` — what the E2E contract proves.
- `docs/use-cases-and-security-boundaries.md` — product use cases and bypasses.
