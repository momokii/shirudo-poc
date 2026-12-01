# How Shirudo works end to end: ownership, rules, and sources

This page explains the **whole Shirudo process**, not just this lab:

- where the software and rules come from;
- what the upstream open-source project controls;
- what you own and decide on the operator host;
- how a signed upatch travels from source to a measured load;
- how a target enforces it and how the operator verifies it.

It is written for engineers who are comfortable with Linux but not necessarily
with security. The official documentation and source code remain authoritative.
This page is a guided map, not a replacement for them.

> For the lab-specific commands, see [Verification](verification.md). For the
> component reference, see [Components](components.md). For deployment choices,
> see [Using Shirudo in a real deployment](using-shirudo.md) and
> [Deployment environments and readiness](environments.md).

## 1. The one-minute version

Shirudo is an open-source platform. The upstream project defines the technical
contract; you run the operator host and the targets; the kernel and TPM enforce
the result.

```text
Upstream code + docs + rules
        ↓ you build/install
Your operator host (private key)
        ↓ builds, signs, publishes
OCI registry (untrusted storage)
        ↓ targets pull
Your target (bpf-next kernel + TPM + signed UKI)
        ↓ enforces and measures
TPM evidence
        ↓
Your operator verifies it offline
```

Your application runs on the target separately. Shirudo is not the application,
not a library inside it, and not a per-app sidecar `[inference]`.

## 2. Who owns what

```mermaid
flowchart TB
    subgraph Upstream["Upstream open-source project"]
        Code["Source code"]
        Docs["Documentation + threat model"]
        License["BSD-2-Clause license"]
    end

    subgraph Operator["Your operator host"]
        Key["Private signing key\n(your custody)"]
        Build["shirudo-build + image generators"]
        Publish["Publish signed artifacts"]
        Verify["Offline attestation verifier"]
    end

    Registry[("OCI registry\nuntrusted storage")]

    subgraph Target["Your target: Linux host/VM"]
        Boot["Signed UKI + initrd"]
        Kernel["bpf-next kernel + BPF LSM"]
        TPM["TPM 2.0"]
        App["Your application\n(separate)"]
    end

    Upstream -->|"you build/install"| Operator
    Key --> Build
    Build --> Publish
    Publish --> Registry
    Registry -->|"pull"| Boot
    Boot --> Kernel
    Kernel --> TPM
    TPM -.->|"quote + certification"| Verify
    Kernel --> App
```

| Layer | Who owns it | What it decides |
|---|---|---|
| **Upstream project** | The open-source project | Code, documentation, kernel ABI and patches, artifact formats, signed-loader design, threat model |
| **Your operator host** | You | Private key, what to sign, where to publish, registry/tree/labels, rollout, verification policy |
| **Your target** | You/platform team | Kernel, boot chain, TPM, UKI, target package, node labels |
| **Kernel + TPM** | Linux/TPM | Enforcement and measurement, not policy |
| **Registry** | You or a provider | Storage only; it is not trusted for integrity |
| **Application** | Your app team | The workload, deployed separately `[inference]` |

## 3. "Open source" and "rules from above": what it means

Shirudo is licensed under **BSD-2-Clause**; BPF programs are dual-licensed
BSD/GPL `[repo]`. The source code is available, the threat model is public, and
the project is pre-release `[docs]`.

"Rules from above" can mean two different things. Separate them:

### Technical rules: upstream

The upstream project defines the technical contract:

- the required bpf-next kernel ABI and carried patches `[docs]`;
- the signed-loader admission path and sealed keyrings `[docs]`;
- the TPM measurement register and attestation format `[docs]`;
- the runtime/config image model, UKI/initrd, and systemd units `[docs]`;
- the security claims and limitations in the threat model `[repo]`.

You cannot change those rules by editing a config file. You can inspect them,
audit them, or fork the project, but the upstream code and `Documentation/` are
authoritative for what Shirudo does `[repo]`. Changing the contract means
maintaining a fork, not setting a preference `[inference]`.

### Policy rules: you, on the operator host

The operator decides the policy:

- who holds the private key and how it is approved;
- which upatches you sign;
- which registry, tree, and labels your targets follow;
- when and how you roll out, canary, or roll back;
- which attestation evidence you accept;
- how you monitor targets and handle incidents.

The upstream project does not run a control plane for your fleet, does not hold
your key, and does not push to your targets `[docs]`. The operator host is
**yours**. That is the ownership boundary.

### Enforcement: kernel + TPM

The target does not "decide" to trust an upatch. For a BPF upatch the kernel
verifies the signed loader against the sealed keyring; for a Java agent upatch
the target verifies the jar in userspace. The TPM records the change `[docs]`. The
target is agentless and has no listening socket `[docs]`.

## 4. The operator host is yours

The operator is a role, not a hosted service. A host with the operator package
and the private key acts as the operator `[docs]`.

```mermaid
flowchart LR
    Key["Private key\nML-DSA-87"] --> CLI["shirudo CLI"]
    CLI --> Helper["shirudo-build\nsigner + clang + veritysetup"]
    Helper --> Artifacts["Artifacts\n.upatch / .bee / runtime / config / UKI"]
    Artifacts --> Client["Registry client"]
    Key --> Verify["attest verify / predict / challenge\n(offline)"]
    Client --> Registry[("OCI registry")]
```

| Piece | What it does |
|---|---|
| Private key + certificate | Signs upatches, unload directives, indexes, trees, config roots, vouchers |
| `shirudo` CLI | Operator commands; also the target binary on the other role |
| `shirudo-build` helper | Signing, clang compilation, image verification; **not installed on targets** |
| Image generators | Runtime image, config image, initrd, UKI bootstrap inputs |
| Registry client | Pushes packages, index, and tree to the OCI registry |
| Offline verifier | `attest predict`, `verify`, `challenge`; no TPM access |
| Artifacts | What you name; the operator keeps no inventory or cache |

Key facts `[docs]`:

- The operator host never loads BPF and never uses a TPM or kernel keyring.
- Any Linux kernel on which the tools run is enough for the operator role.
- The operator is stateless: it writes the key pair and the files you name, and
  keeps no fleet inventory or record of what it published.
- The private key stays on the operator. A target holds only public
  certificates.
- If the signing key is compromised, the attacker can sign code every target
  accepts. The operator host is the trust anchor; protect it accordingly.

## 5. The full end-to-end process

```mermaid
sequenceDiagram
    autonumber
    participant U as Upstream project
    participant O as Operator host
    participant R as OCI registry
    participant T as Target
    participant P as TPM

    U->>O: source, docs, kernel patches, license
    O->>O: install operator package, create keys
    O->>O: build runtime/config images and UKI inputs
    O->>R: publish signed packages, index, tree
    T->>T: boot signed UKI + initrd
    T->>T: shirudo init: enroll, seal, bind register
    T->>R: timers pull signed index/tree
    R-->>T: packages and tree operations
    T->>T: verify signature, load signed loader, attach LSM
    T->>P: extend NV register
    P-->>O: quote + certification
    O->>O: attest predict + verify offline
    T->>T: application workloads run separately
    O->>R: publish unload or new version
```

### Phase by phase

| Phase | Who acts | What is created or checked | What can go wrong |
|---|---|---|---|
| **1. Upstream source** | Upstream project | Code, docs, kernel patches, threat model, license | Wrong/incompatible kernel or an unsupported platform |
| **2. Operator setup** | You | Operator package, key pair, key custody | Key on the wrong host; weak custody |
| **3. Build** | Operator | Runtime image, config image, target binary, UKI/initrd inputs, upatches | Missing tool, wrong kernel/BTF, unsigned artifacts |
| **4. Publish** | Operator | Signed package, signed index, signed tree | Wrong registry/namespace; missing certificate |
| **5. Target setup** | You/platform | bpf-next kernel, TPM, UKI, target package, images, labels | Stock kernel, no TPM, no measured boot |
| **6. Boot** | Target | `shirudo init` from initrd: mounts images, enrolls certs, seals keyrings, binds register | Missing TPM/systemd/dracut, keyring mismatch |
| **7. Pull** | Target timers | `bpm repo update`, `bpm upgrade`, `bpm tree sync` | Unreachable registry; wrong config/labels |
| **8. Load** | Target kernel | Signature check, signed loader, LSM attach, pin, TPM extend | Bad signature, attach point full, policy mismatch |
| **9. Attest** | Target + operator | TPM quote, register certification, eventlog, nonce, offline verify | Wrong expected state; missing AK/EK; replay/relay |
| **10. Operate** | You | Status, telemetry, canary, upgrade, unload, incident response | No inventory; no backup; no rollback path |

Checkpoints worth knowing:

- `shirudo init --check-only` checks the kernel ABI and required LSM hooks before
  enforcement `[docs]`.
- A healthy first boot reports `Status: ok`, `Bound in: initrd`, and `Pending: no`
  `[docs]`.
- A load/unload is measured; attestation `verdict: ok` means the nonce, quote,
  register, eventlog, and expected state agree `[docs]`.
- The signature proves **origin and integrity**, not that the shield is a correct
  mitigation `[docs]`.

## 6. The rules layer map

```mermaid
flowchart TB
    Upstream["Upstream technical contract\nkernel ABI, signed loader, TPM register, units"]
    Code["Shirudo code and target units"]
    Kernel["Kernel + TPM enforce"]
    Policy["Your operator policy\nkeys, what to sign, registry/tree/labels"]

    Upstream --> Code --> Kernel
    Policy -->|"signs and publishes"| Code
```

| Area | Fixed by upstream? | You decide? |
|---|---|---|
| bpf-next ABI and carried patches | Yes `[docs]` | No (unless you maintain a fork) |
| Signed-loader admission and sealed keyring | Yes `[docs]` | No |
| TPM register, eventlog, evidence format | Yes `[docs]` | No |
| Runtime/config image model and systemd units | Yes `[docs]` | Image contents/config |
| Key custody and approval | No | Yes |
| What to sign and publish | No | Yes |
| Registry, tree, labels, selectors | No | Yes |
| Which hardware/VM, disk layout, and boot configuration | No | Yes (platform team) |
| Application deployment | No | Yes (app team) |

This is the practical meaning of "open source with rules from above": the
protocol and security contract are upstream; the deployment policy is yours.

## 7. Sources and how to avoid hallucination

Shirudo has several kinds of sources. Use the right one for the question.

| Question | Authoritative source |
|---|---|
| What does a command or format do? | Code + `Documentation/` in the upstream repository `[repo]` |
| What is the security design, threat model, or residual risk? | `Documentation/security/threat-model.rst` `[repo]` |
| What does a deployment require? | Official operate/plan and deploy pages `[docs]` |
| What is the license? | Upstream `LICENSE` (BSD-2-Clause) `[repo]` |
| What did the announcement claim? | OpenAI announcement — context, not the technical contract `[docs:openai]` |
| What does this lab do differently? | This repository's docs with `[inference]` markers |

Rules for reading claims:

- `[docs]` — from official documentation.
- `[repo]` — from upstream source, scripts, or docs.
- `[docs:openai]` — from the announcement; may describe intent, not shipped
  behavior.
- `[inference]` — the author's conclusion or operational advice; not a product
  guarantee.

If a claim has no marker and no link, treat it as unverified. The code and
upstream `Documentation/` are authoritative for behavior; the announcement is
not `[repo]`.

## 8. The same process in this lab

The lab is a shortcut through the same phases:

| Phase | Lab shortcut |
|---|---|
| Upstream | Pinned checkout `4973f9b` |
| Operator | Same container, throwaway test key |
| Build | Builds with the test kernel/BTF |
| Publish | Direct 9p copy; `make e2e-registry` adds a direct OCI tag install |
| Target | QEMU guest, CI bpf-next kernel, `swtpm` |
| Boot | Test initrd; no production UKI/Secure Boot |
| Load | Direct `shirudo-runtime upatch load` |
| Attest | Test nonce/certificates; `verdict: ok` |
| Application | Upstream CVE reproducer |

The lab proves the signed-upatch and measurement path. It does not prove a
production environment. See [Verification](verification.md) and
[Lab vs production](using-shirudo.md#9-lab-vs-production).

## 9. A simple mental model

Think of it as an open-source kitchen:

- the **upstream project** publishes the recipe and the safety rules;
- **you** own the kitchen (operator host) and the signing stamp (private key);
- the **registry** is the delivery service; it can lose a parcel but cannot forge
  the stamp;
- the **target** is a restaurant with a bouncer (kernel) and a notary (TPM);
- the **application** is the meal served inside; it is not the kitchen.

The analogy is only a teaching aid; the technical rules are in the sources
above.

## 10. References

- Upstream repository: <https://github.com/shirudo-dev/shirudo>
- Upstream license: <https://github.com/shirudo-dev/shirudo/blob/main/LICENSE>
- Upstream agent guidance: <https://github.com/shirudo-dev/shirudo/blob/main/AGENTS.md>
- Upstream threat model: <https://docs.shirudo.dev/security/threat-model.html>
- Operator and target: <https://docs.shirudo.dev/concepts/operator-and-target.html>
- Install Shirudo: <https://docs.shirudo.dev/start/install.html>
- Deployment checklist: <https://docs.shirudo.dev/operate/deploy/deployment-checklist.html>
- System requirements: <https://docs.shirudo.dev/operate/plan/system-requirements.html>
- Upatch concepts: <https://docs.shirudo.dev/upatches/learn/concepts.html>
- Attest targets: <https://docs.shirudo.dev/operate/run/attest.html>
- This repository's components: [components.md](components.md)
- This repository's use cases and limits: [use-cases-and-security-boundaries.md](use-cases-and-security-boundaries.md)
- This repository's deployment model: [using-shirudo.md](using-shirudo.md)
- This repository's environments: [environments.md](environments.md)
