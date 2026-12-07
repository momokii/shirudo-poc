# Using Shirudo in a real deployment

> This is a **production-oriented overview**, not a copy-paste installation
> guide. The official [deployment checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html)
> is authoritative. The `make e2e` lab is a simplified proof; the
> [lab vs production](#9-lab-vs-production) table shows what it does not cover.
>
> New to the terms? Read [Shirudo explained simply](explained-simply.md) and the
> [glossary](glossary.md) first.

> For the ownership model, open-source rules, and the full process from
> upstream to attestation, read
> [How Shirudo works end to end](end-to-end-process.md) first.

## 1. The two roles

Every Shirudo deployment has two roles `[docs]`:

| Role | What it is | What it holds |
|---|---|---|
| **Operator** | A host you use to build, sign, publish, and verify | The private signing key; command-line tools; artifacts it names |
| **Target** | A Linux machine that enforces the decision | Public certificates; TPM 2.0; the runtime and config images |

One binary serves both roles. The role is detected from what is on the machine:
a machine with the private key acts as an operator; a machine whose kernel
enrolled Shirudo's certificates and attached its enforcement acts as a target
`[docs]`. A development host can hold both roles.

The packages reflect the split: `shirudo-operator` and `shirudo-target` both
install `/usr/bin/shirudo`, so they conflict and one host takes one role `[docs]`.
A development host that needs both runs Shirudo from a checkout instead.

## 2. What "operator" actually means

The operator is **not a daemon, a control plane, or a per-target service**. It is
a role: a host with the operator package and the private signing key `[docs]`.

What the operator does:

- creates the signing key and certificate (`shirudo genkey`);
- builds and signs upatches, unload directives, package indexes, tree
  publications, config image roots, and key vouchers;
- builds the runtime and config images with the image generators;
- publishes packages to an OCI registry;
- verifies TPM evidence **offline** with `attest predict`, `verify`, and
  `challenge` `[docs]`.

What the operator does **not** do:

- it does not listen on a socket or push code to targets;
- it does not keep a fleet inventory, cache, or record of what it published;
- it does not hold the target's runtime state;
- it does not run on the target.

The operator is **stateless**: it writes only the key pair and the files the
caller names. An operator host can be rebuilt from the key plus the artifacts,
and every verification input is named on the command line `[docs]`. That is why
there is no central dashboard or database to back up beyond the key material and
build inputs.

The operator package contains the `shirudo` CLI, the `shirudo-build` helper, a
quote checker, image generators, `vmlinux.h`, and BPF headers. The signing code
lives in `shirudo-build`; the target package does not install it `[docs]`.

## 3. What "target" actually means

A target is a Linux machine with:

- a bpf-next kernel with the signed-loader ABI and Shirudo's carried patches;
- TPM 2.0 exposed as `/dev/tpmrm0`;
- a measured boot chain: a signed UKI with a dm-verity runtime image and a signed
  config image;
- the target package, dracut module, and systemd units `[docs]`.

At boot, `shirudo init` runs from the initrd, mounts the authenticated images,
enrolls the trusted certificates into the `.bpf` and `.dm-verity` keyrings,
seals them, loads the enforcement programs, restores archived upatches, and binds
the per-boot TPM measurement register. A second `init` from the root filesystem
checks that work and records it `[docs]`.

The target is **agentless**: no daemon and no listening socket. Every operation
is a one-shot command started by root or a systemd timer: init, package and tree
updates, status keepalives, map export, XDP reconcile `[docs]`.

## 4. Where does the application run?

Your application is **separate** from Shirudo `[inference]`.

- The target is the Linux machine or VM. Your application runs on that target as
  it did before: processes, containers, or workloads on the target's root
  filesystem.
- Shirudo starts from the initrd **before** those workloads, enforces at the
  kernel level, and pulls packages on timers. It is not a library imported by
  the application and not a per-application sidecar.
- The operator is not deployed with the application. It is a separate build and
  signing role.
- The application does not call Shirudo to "enable protection". The operator
  signs, publishes, and the target pulls; the kernel enforces.
- Nothing in the target listens for the application or for the operator.

For a container platform, the target is the **node or host**, not each pod
`[inference]`. The node needs the required kernel and boot chain. Shirudo is not a
per-pod sidecar. Check
[Interoperability](https://docs.shirudo.dev/operate/plan/interoperability.html)
for software that loads its own BPF: tools such as Falco, Cilium, or bpftrace
cannot load their programs as-is on an enforcing target `[docs]`.

## 5. Who controls what

The operator controls the security decision. The platform team controls the
target. The application team controls the application.

| Decision | Controlled by | Mechanism |
|---|---|---|
| Which BPF code is allowed | Operator | ML-DSA-87 signature over the loader/payload |
| Which targets trust which signers | Operator / platform | Signed config image: certificates, vouch/revoke |
| Which packages/tree a target follows | Operator / platform | Signed config image: repository definitions, tree subscription |
| Which operations apply to a target | Operator / platform | Tree selectors and node labels |
| Kernel and boot chain | Platform team | bpf-next kernel, UKI, dm-verity, Secure Boot |
| TPM evidence and expected state | Operator / verifier | Nonce, certificates, expected register/PCRs/config root |
| Monitoring and alerts | Operations | OTLP collector and optional backend |
| Application deployment | Application team | Separate application pipeline |

Delivery is **pull-based** `[docs]`:

1. The operator signs a package and adds it to a signed repository index or a
   signed upatch tree.
2. The target's timers fetch the index/tree and verify signatures against the
   certificates in its signed config image.
3. The target loads matching upatches. For a BPF upatch the kernel verifies the
   signed loader; for a Java agent upatch the target verifies the jar's
   signature in userspace. The TPM records the change `[docs]`.
4. There is no push channel, no SSH integration, and no fleet state on the
   operator `[docs]`.

A config image is where the operator changes repositories, certificates, tree
subscription, node labels, vouched/revoked keys, and export settings. Its root
hash is signed, and `shirudo image update` activates a new config without a
reboot `[docs]`. Tree operations can select on kernel release, build ID,
architecture, kernel configuration, and node labels, so one publication can
serve a mixed fleet `[docs]`.

## 6. What a deployment looks like

```mermaid
flowchart LR
    subgraph OperatorSide["Operator side"]
        Key["Private signing key"]
        Build["shirudo build\nbpm build/push"]
        Verify["attest predict / verify"]
    end

    Registry[("OCI registry\nsigned index + tree")]

    subgraph Target["Target: Linux machine with TPM 2.0"]
        UKI["Signed UKI + initrd"]
        Runtime["dm-verity runtime image"]
        Config["Signed config image"]
        Init["shirudo init\n(initrd)"]
        Kernel["bpf-next kernel\n+ BPF LSM"]
        State["bpffs + /var/lib/shirudo"]
        TPM["TPM NV register\n+ eventlog"]
        Timers["systemd timers\npull + export"]
        App["Your application/workloads"]
    end

    Key --> Build
    Build --> Registry
    Registry --> Timers
    Timers --> Kernel
    UKI --> Init
    Runtime --> Init
    Config --> Init
    Init --> Kernel
    Init --> State
    Init --> TPM
    Kernel --> App
    TPM -.-> Verify
```

You choose how many targets, registries, and operator hosts you run. The
operator is not deployed per target. The target is the unit you provision, and
each target pulls from the registry/tree it is configured to follow.

## 7. What you need before you start

For environment-specific guidance (bare metal, VM/cloud, Kubernetes, containers,
edge), read [Deployment environments and readiness](environments.md).

From the official requirements and deployment checklist `[docs]`:

- hardware or VM with TPM 2.0;
- bpf-next kernel with the signed-loader ABI, the carried patches, BPF LSM, and
  the dm-verity keyring;
- systemd and dracut in the initrd;
- an operator host with the operator package, `veritysetup`, `mkfs.ext4`, and
  clang/LLVM;
- signing keys and their custody decided;
- a signed runtime image, a signed config image, a generated initrd, and a
  signed UKI;
- an OCI registry for packages/index/tree;
- a collector if you want telemetry;
- a backup, incident, and upgrade procedure.

See [System requirements](https://docs.shirudo.dev/operate/plan/system-requirements.html)
for the full list.

## 8. Deployment checklist summary

The official checklist has 26 items in five phases `[docs]`. Do not treat the
summary below as a replacement for the linked pages.

| Phase | What happens | Official page |
|---|---|---|
| **Plan** | TPM/kernel/boot requirements, hardening and PCR choice, operator host, signing keys and custody | [Deployment checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html) |
| **Build on the operator** | Config image, repositories/tree/labels/collector, runtime bootstrap, runtime image, version ID, UKI bootstrap | [Boot integration](https://docs.shirudo.dev/operate/deploy/boot-integration.html) |
| **Prepare the target** | Target package/dracut, images, unit drop-ins, environment files, initrd, signed UKI | [Boot integration](https://docs.shirudo.dev/operate/deploy/boot-integration.html) |
| **Boot and enroll** | First boot status, attestation key/endorsement key, expected PCRs/register/config root, first packages | [Initialize a target](https://docs.shirudo.dev/operate/deploy/initialize.html), [Attest targets](https://docs.shirudo.dev/operate/run/attest.html) |
| **Run** | Alerts, scheduled attestation, backup, incident procedure, upgrade canary | [Read status](https://docs.shirudo.dev/operate/run/read-status.html), [Attest targets](https://docs.shirudo.dev/operate/run/attest.html), [Upgrade](https://docs.shirudo.dev/operate/maintain/upgrade.html) |

For many targets, see [Setup, usage patterns, and multiple targets](setup-and-scaling.md).

The first boot must report `Status: ok`, `Bound in: initrd`, and `Pending: no`.
The target then pulls its first packages through the timers, and the operator
records the expected register/PCR values for future attestation `[docs]`.

## 9. Lab vs production

| Area | This lab (`make e2e`) | A real deployment |
|---|---|---|
| Operator | One container, throwaway test key, direct file copy | Operator host/package, protected ML-DSA-87 key, image generators, registry |
| Target | QEMU guest, CI bpf-next kernel, software TPM | Hardware/VM, required kernel, TPM 2.0, measured UKI, dm-verity |
| Boot | Simple test initrd | Signed UKI, measured boot, Secure Boot, PCR binding |
| Delivery | Local 9p; `e2e-registry` adds direct OCI tag; `e2e-registry-index` adds one-target signed index + timer/service | OCI registry, fleet signed index/tree, rollout policy |
| Config | Test runtime/config bundle | Signed config image with repositories, certificates, labels, vouch/revoke |
| Attestation | Test nonce and test certificates | Nonce, pinned AK/EK, expected PCRs/register/config root, monitoring |
| Application | Reproducer as the workload | Your application, deployed separately on the target |
| Scope | One CVE primitive, one VM | Fleet, keys, upgrades, incidents, backups, interoperability |

The lab **does not install Shirudo on your production host** and is not a
production deployment guide.

## 10. Decisions you need to make

1. **Key custody.** Who holds the private key, where it lives, how it is backed
   up, and who can approve a signature. The operator is the trust anchor.
2. **Targets and kernel.** Which machines/VM images get the custom bpf-next
   kernel and measured boot; how you roll out and upgrade them.
3. **Registry and tree.** Which OCI registry holds packages/index/tree, which
   targets subscribe to which tree, and which labels/selectors scope operations.
4. **Attestation.** Which verifier runs, which nonce policy, which expected
   PCRs/register/config root, and how often.
5. **Monitoring.** Whether to run a collector/backend and which alerts matter.
6. **Incident and rollback.** What to do for a `tampered` target and how to
   unload or replace a shield.
7. **Application compatibility.** Which workloads and security tools run on the
   target; check interoperability before enforcing.
8. **Resources.** Target memory/CPU, eventlog growth, registry traffic, and
   image sizes.

## 11. Next steps

- [Components](components.md) — every piece and what it does.
- [How Shirudo works end to end](end-to-end-process.md) — ownership, rules, sources, and diagrams.
- [Use cases and security boundaries](use-cases-and-security-boundaries.md) — what it is for, when not to use it, and what can bypass it.
- [Setup, usage patterns, and multiple targets](setup-and-scaling.md) — what to set up, multiple VMs, capacity, and canary rollout.
- [Authoring with an agent](agent-authoring.md) — how an agent drafts and tests
  an upatch, and where the human signs.
- [Official install](https://docs.shirudo.dev/start/install.html)
- [Official deployment checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html)
- [Deliver packages](https://docs.shirudo.dev/operate/run/deliver-packages.html)
- [Attest targets](https://docs.shirudo.dev/operate/run/attest.html)
