# Is Shirudo valid enough to use?

Snapshot: **2026-12-11**.

## Short answer

**Valid for a lab, PoC, controlled evaluation, or staging experiment.**
**Not valid as a supported production dependency.**

“Valid” is not one property. It depends on what you are validating:

| Use | Valid? | Why |
|---|---|---|
| Learning how signed BPF live patches work | **Yes** | Real code, real kernel enforcement, TPM evidence, repeatable lab |
| Evaluating Shirudo for a future deployment | **Yes** | You can test the mechanism and its limits on a disposable target |
| Controlled staging with a real kernel/TPM | **Conditionally** | Only with the exact kernel, TPM, boot chain, keys, and workload; no stable support |
| Production critical system | **No, not as a supported product** | Pre-release, no stable release, no compatibility promise |
| Regulated/compliance environment | **No** | No certification, stable branch, or vendor support commitment found |
| “Set it and forget it” runtime security | **No** | It is a scoped mitigation, not a replacement for upgrades or a full security program |

## What is real and technically valid

The mechanism is not vaporware:

- the upstream repository is active (`pushed_at` 2026-12-10 at the snapshot);
- the target kernel verifies a signed loader before BPF load;
- the lab proves a signed upatch blocks one tested path and restores it on
  unload;
- TPM evidence is verified offline;
- the lab's negative tests show a rogue signer, a tampered package, and a wrong
  unload are refused;
- signed config/index delivery and timer upgrade are exercised. `[repo]`

That makes the **concept and implementation** valid enough to study and
evaluate.

## What is not valid

### Production support

Official FAQ:

> “Not yet. shirudo is pre-release and has no stable releases or supported
> release branches…”

Official versions page:

> “There is no shirudo software release. main is the development branch…”

Until a stable release and compatibility promise exist, production use is a
risk acceptance, not a supported deployment. `[docs]`

### Guaranteed mitigation correctness

Official FAQ:

> “A signed upatch does not mean it works.”

The signature proves who built it; the verifier proves memory safety;
attestation proves what loaded. Whether the shield actually mitigates is the
author's/testing job. `[docs]`

### Protection from kernel/key compromise

A kernel exploit or a module signed by a trusted key bypasses checks made in
that kernel. A compromised operator key can sign anything. `[docs]`

### Protection from the host outside the target

If the target is a VM, Shirudo protects the tested kernel paths inside that
guest. A compromised host/hypervisor is outside that boundary. `[inference]`

### Fleet control and upgrades

Shirudo is pull-based, one instance per host, with timers. It is not a fleet
manager or control plane, and it does not replace kernel/application upgrades. `[docs]`

## Conditional: what “using it” would require

If you choose to use it outside a disposable lab, treat it as an engineering
risk decision:

1. Pin an exact upstream commit and build, not `main` floating.
2. Use a kernel with the required signed-loader ABI/patches and validate the
   exact target kernel.
3. Use a hardware TPM 2.0 and a real measured boot/Secure Boot chain.
4. Protect the operator signing key; a stolen key defeats the trust model.
5. Test the exact CVE and workload, including false positives and rollback.
6. Keep normal kernel/application upgrades; the upatch is a temporary window.
7. Monitor attestation/status and have a fallback path.
8. Accept that there is no stable support/compatibility promise at this stage.

Those are engineering mitigations for using a pre-release system; they do not
turn it into a supported production product. `[inference]`

## Recommended framing

Use:

> “Shirudo is a promising pre-release mechanism for signed runtime
> mitigations. I can evaluate it in a lab or controlled staging, with explicit
> limits and risk acceptance.”

Do not use:

> “Shirudo is production-ready and future-proof.”

## Bottom line

- **Valid as a PoC/learning/evaluation tool:** yes.
- **Valid as a supported production security control:** no, not yet.
- **Valid if you accept pre-release risk and engineer around it:** conditionally,
  with a real kernel, hardware TPM, protected keys, testing, monitoring, and
  upgrades.

## Sources

Primary:

- [Shirudo FAQ](https://docs.shirudo.dev/start/faq.html) — production status,
  signature/upatch limits, WAF/upgrade relationship.
- [Versions and compatibility](https://docs.shirudo.dev/reference/versions.html)
  — no release, no stable branches, no compatibility promise.
- [Security model](https://docs.shirudo.dev/security/security-model.html) —
  adversary and enforcement boundary.
- [System requirements](https://docs.shirudo.dev/operate/plan/system-requirements.html)
  — kernel/TPM requirements.
- [GitHub repository](https://github.com/shirudo-dev/shirudo) — activity at
  the snapshot.

Local:

- `lab/2026-12-11-shirudo-status-boundaries.md`
- `docs/expectations.md`
- `docs/verification.md`
