# What Shirudo can and cannot protect

This page is for someone who has just run the lab and asks:

> “Okay, the proof passed. What does that actually mean I can rely on?”

The short version:

> Shirudo can provide **fast, signed, kernel-level mitigation with TPM-backed
> evidence** on a prepared target. It does **not** make an application secure,
> detect every attack, replace a kernel update, or manage a fleet.

Everything below is about the product; the lab has additional limits listed in
[Verification](verification.md) and [Use cases and security boundaries](use-cases-and-security-boundaries.md).

## 1. After the PoC, what may you say?

| Observation | What it supports | What it does **not** support |
|---|---|---|
| The signed loader is accepted | The artifact is authentic and the kernel admitted it `[docs]` | The shield is correct, complete, or side-effect free |
| The reproducer is `BLOCKED` | This tested path is refused while the shield is loaded `[repo]` | Every variant of the attack is blocked |
| `SPLICE_BLOCKED` | The precise probe is refused while ordinary copy still works `[repo]` | The whole application is safe |
| Unload restores `SAFE`/`SPLICE_OK` | The tested change is reversible `[repo]` | Production rollback is tested |
| TPM `verdict: ok` | The target's boot/load state matches what the verifier expected `[docs]` | The application is uncompromised or the mitigation is correct |
| Multi-VM proof passes | The same artifact works on those independent lab targets `[repo]` | Fleet scale, a real registry, or production boot |

The most precise sentence after a passing lab is:

> **On this disposable test target, for this tested primitive, the signed
> upatch loaded, blocked the path, unloaded, and produced TPM evidence that the
> verifier accepted.**

## 2. Best case: when Shirudo is at its strongest

“Best case” does **not** mean “maximum security”. It means the conditions fit
the mechanism:

1. **The behavior is specific and testable.**
   You can name the operation, the hook, what must be refused, and what must
   keep working `[docs]`.
2. **A narrow hook covers it.**
   An LSM hook or a targeted `fmod_ret`/uprobe/tracepoint sees the operation.
   A broad block is possible but may break legitimate workloads.
3. **You control the platform.**
   The target has the required bpf-next kernel, TPM 2.0, signed UKI, measured
   boot, and the target package `[docs]`.
4. **You test the exploit and the workload.**
   `BLOCKED` alone is not enough; the real workload must still work.
5. **The operator key is protected.**
   A compromised signing key can sign code every target accepts `[docs]`.
6. **You can roll out and roll back.**
   A canary target, a signed unload/delete path, and evidence collection exist.
7. **The verifier pins expectations.**
   AK name, PCRs, register, config root, and nonce are checked, not inferred
   from a target's self-report `[docs]`.

In those conditions, the strongest realistic outcomes are:

| Outcome | Best-case use |
|---|---|
| **CVE stopgap** | Block the vulnerable kernel path while a fixed kernel or live patch is prepared `[docs]` |
| **Attack-surface reduction** | Remove a kernel operation a workload never needs |
| **Workload confinement** | Limit programs/files/networks for containers, Pods, or LLM agents `[docs]` |
| **Runtime visibility** | Signed probes export observations through OTLP `[docs]` |
| **Evidence** | TPM-signed proof of boot and loaded upatches, verified offline `[docs]` |

The best case still means:

- **one policy**, not a universal security guarantee;
- **one kernel path**, not all vulnerabilities;
- **mitigation**, not the permanent kernel fix;
- **provenance**, not correctness.

## 3. Conditional: useful, but only with validation

These are legitimate uses only when you prove the condition:

| Use | Condition that must hold | What can go wrong |
|---|---|---|
| CVE mitigation | The hook actually covers the vulnerable path | A different call path, variant, or kernel build bypasses it |
| Sandbox | The policy covers the workload’s real operations | The app still has the original hole; sandbox limits impact only `[repo]` |
| Observability | The chosen hook sees the events you need | Missing events or overhead; observation is not prevention |
| Hardening | The removed operation is truly unnecessary | Breaks a legitimate workload or misses another path |
| Fleet rollout | Targets can pull and be attested | No inventory, no push, no remote management `[docs]` |

For these, a passing proof is a **starting point for validation**, not an
acceptance certificate.

## 4. Not guaranteed: do not claim these

| You might hope for | Reality |
|---|---|
| “Shirudo patches the kernel” | It is a mitigation; the fixed kernel is still required `[docs]` |
| “It stops all attacks” | It enforces the loaded policy, at the hooks it covers |
| “It detects malware/EDR” | No signature database or general detection engine `[docs]` |
| “It scans for vulnerable software” | Shirudo keeps no fleet inventory, and it does not scan package contents for vulnerabilities `[inference]` |
| “It manages my fleet” | No push, no control plane, no inventory `[docs]` |
| “It protects the application” | The app is separate; an app flaw remains an app flaw `[inference]` |
| “Root cannot bypass it” | Root with kernel write, a trusted module, or a kernel exploit goes around every check `[docs]` |
| “The key can be anywhere” | A compromised signing key can sign code every target accepts `[docs]` |
| “It works on a stock kernel” | It needs the required bpf-next kernel, TPM, UKI, and boot chain `[docs]` |
| “It coexists with every BPF tool” | BPF-based agents/CNI/tracing cannot load their programs on an enforcing target `[docs]` |
| “A signature means correct” | Signature proves origin/integrity, not that the mitigation works `[docs]` |
| “Old signed content is harmless” | A registry can withhold or replay older signed content `[docs]` |
| “It has a stable release and compatibility promise” | `main` is development; no format carries a compatibility promise `[docs]` |
| “I can run more than one instance per host” | One Shirudo instance runs per host `[docs]` |

## 5. The expectation ladder

```text
Authenticity          strong: ML-DSA-87 signatures
Admission             strong while kernel/keyring/boot are trusted
Enforcement           conditional: only the loaded policy, at its hooks
Mitigation correctness not proven by signing; test the exploit and workload
Coverage              path-specific; not every CVE, app, or attack
Fleet delivery        pull-based; no inventory or control plane
Production readiness  not claimed; no release or compatibility promise
```

Use this ladder when reading a demo:

- a green proof moves you up the **mechanism** ladder;
- it does not move you to “the application is secure”;
- it does not move you to “the fleet is managed”.

## 6. The security model's hard limits

The official security model lists the limits; the important ones are:

- only signed BPF is admitted, but any artifact the key **ever** signed can
  load; in-kernel BPF and classic BPF are outside the gate `[docs]`;
- enforcement depends on pins/mounts and descriptors; a stopped runtime command
  keeps its descriptors `[docs]`;
- offline writes can bypass the state seal `[docs]`;
- initial session-key enrollment trusts the initrd; the config PCR is not
  guarded `[docs]`;
- TPM evidence is only the TPM-signed parts, and only if the verifier pins the
  key, binding, and expected state `[docs]`;
- registry can withhold/replay signed content `[docs]`;
- the main adversary is root **without** the signing key; root can run the
  runtime binary, so the command interface is the boundary `[docs]`.

If your threat model includes a compromised kernel, a compromised boot chain,
or a stolen operator key, Shirudo is not the control that saves you.

## 7. Best-case checklist before trusting a use case

- [ ] Is the vulnerable operation at a hook Shirudo can actually see?
- [ ] Does the mitigation refuse only what is necessary?
- [ ] Did you test the real workload, not just the reproducer?
- [ ] Did you test the same kernel/build that will ship?
- [ ] Is the TPM/boot chain trusted and measured?
- [ ] Is the signing key protected and the operator host trusted?
- [ ] Can you verify TPM evidence with pinned expectations?
- [ ] Can you roll out to canary, monitor, and unload/rollback?
- [ ] Do you accept that this is a mitigation, not a kernel fix?
- [ ] Have you documented what remains unprotected?

If any answer is “no”, your expected protection is lower than the demo
suggests.

## 8. What the lab proves, and what it does not

The lab proves one CVE primitive on a disposable QEMU guest, with a test key,
`swtpm`, and a 9p copy (or a local OCI direct-tag install). It does not prove:

- a production UKI/Secure Boot chain;
- a physical TPM or real fleet;
- a production-scale signed-index subscription or timer policy (the lab
  proves one target and one repository; fleet rollout is still out of scope);
- every attack variant or application behavior;
- that a custom upatch is correct;
- that your operator key is safe.

See [Verification](verification.md), [Local OCI registry E2E](registry-e2e.md),
and [Use cases and security boundaries](use-cases-and-security-boundaries.md).

## 9. Sources

- [Who is Shirudo for](https://docs.shirudo.dev/start/who-is-shirudo-for.html)
- [Security model](https://docs.shirudo.dev/security/security-model.html)
- [Threat model](https://docs.shirudo.dev/security/threat-model.html)
- [How Shirudo compares](https://docs.shirudo.dev/concepts/comparisons.html)
- [Hardening checklist](https://docs.shirudo.dev/operate/plan/hardening.html)
- [Interoperability](https://docs.shirudo.dev/operate/plan/interoperability.html)
- [System requirements](https://docs.shirudo.dev/operate/plan/system-requirements.html)
- [Use cases and security boundaries](use-cases-and-security-boundaries.md)
- [App sandbox README](https://github.com/shirudo-dev/shirudo/blob/main/upatches/app-sandbox/README.md)
- [Post-quantum keys](post-quantum-keys.md)
