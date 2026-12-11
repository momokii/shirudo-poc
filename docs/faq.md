# FAQ

Short answers for engineers who are new to Shirudo or to security tooling.

## Do I need a cybersecurity background?

No. You need basic Linux and Docker familiarity: running commands, reading
paths, and understanding that a VM is separate from the host. The
[plain-language guide](explained-simply.md) defines the security terms as they
appear.

## Is it safe to run on my laptop?

The target is a disposable QEMU guest, not your host. The signing key is a
throwaway test key. Do not use production keys, do not point the lab at
production, and do not put sensitive data in the guest. The container runs
`--privileged` because `libguestfs` needs it; see [Security](security.md).

## Why Docker and a VM? Why not just Docker?

A container shares the host kernel. Shirudo needs a bpf-next kernel with the
signed-loader ABI and carried patches, TPM 2.0, and a measured boot chain `[docs]`.
A normal container cannot provide those `[inference]`. The container is the
workshop and the QEMU host; the guest VM is the target.

## Why can't I install Shirudo on the host?

The host kernel is `7.0.0-43-generic`, not a bpf-next kernel with the required
patches, and it does not boot from a measured UKI. The lab does not modify the
host kernel.

## What is the exploit in this lab?

It is the upstream CVE-2026-31431 reproducer `[repo]`, not a weaponised exploit.
It exercises the `AF_ALG` zero-copy splice path and reports whether the page
cache was corrupted. A separate precise probe checks the splice precondition.

## Why does it print SAFE before the shield?

`SAFE` means the reproducer reached the vulnerable path and the page cache was
not corrupted. It does not mean the vulnerable primitive is absent. The precise
probe prints `SPLICE_OK`, which confirms the primitive was accepted. The shield
turns both into `BLOCKED` and `SPLICE_BLOCKED`.

## Why does it print UNSUPPORTED?

There are two common reasons:

1. A fresh VM boots with `crypto.af_alg_restrict=1`, so an unprivileged user
   cannot open the AF_ALG interface. The E2E script sets it to `0`
   automatically; for a manual run, do it as root inside the guest:

   ```bash
   sysctl -w crypto.af_alg_restrict=0
   ```

2. You selected `CASE=cve-2026-31431-broad`. That case loads a broad
   `socket_create` fix that removes AF_ALG entirely, so the probe cannot create
   an interface. `UNSUPPORTED` is the expected result for that case, not a
   failure. See [Selectable cases](cases.md).

## How do I choose another CVE or vulnerability case?

```bash
bash shirudo-lab cases                                  # list
bash shirudo-lab case-info --case cve-2026-31431-broad  # details
bash shirudo-lab e2e --case cve-2026-31431-broad        # full E2E
```

Only `full-e2e` cases can be selected; detector, Java, and sandbox entries are
`catalog-only` because they do not have a deterministic kernel reproducer in
this lab. See [Selectable cases](cases.md).

## Why run the reproducer as nobody?

It shows that an ordinary account, not root, can reach the vulnerable path. The
shield then blocks it for that account. The target commands (`upatch load` and
`unload`) still require root.

## What does "measured" mean?

The kernel extended the TPM measurement register and appended an eventlog record
for the load or unload `[docs]`. The operator can verify that record offline.

## What does `verdict: ok` prove?

The operator's offline check passed: nonce, attestation key, quote, register,
eventlog replay, and state. It proves the target's TPM signed that state. It does
not prove the shield is a correct mitigation `[docs]`.

## Does this mean my system is protected?

No. The lab proves a specific primitive is blocked on the test VM. Production
protection requires deploying Shirudo to a target with the required kernel,
measured boot, and TPM, following the upstream deployment guidance `[docs]`.

## Why is the container privileged?

`libguestfs`/`virt-customize` needs more access than `--cap-add SYS_ADMIN` for
its appliance and loop devices. A privileged container is not a hard security
boundary. The guest is the target boundary. Do not mount the Docker socket or
sensitive host paths.

## Why does `make vm` say a VM name already has state?

The test-VM framework does not overwrite an existing disk and TPM state. Use
`make vm-reset VM_NAME=<name>` to recreate it, or choose a new name.
`make e2e-multi` cleans its own `poc-fleet-*` names first; if it still reports
the error, another run is using the state or the clean failed, and the script
now reports that failure instead of suppressing it.

## The error says `VM 'quickstart' is not running`

The framework was asked for `quickstart`, but another VM is running. List the
actual names:

```bash
make vm-list
```

Then use the running name:

```bash
make shell VM_NAME=<running-name>
```

The E2E test uses `poc-e2e` and does not touch your interactive VM.

## Why does `make e2e` reset `poc-e2e`?

It needs a clean VM for exactly one load/unload cycle, so the TPM prediction is
deterministic. It does not reset other VM names.

## Where are the logs and evidence?

`results/` contains the E2E evidence and summary. VM logs live in the Docker
volume under `build/test-vm/vms/<name>/`. See
[Operations](operations.md#logs).

## Can I add another CVE or shield?

Yes. See [Contributing](contributing.md#adding-a-new-proof). Use an upstream
fixture or a public reproducer, run it in the disposable guest, add assertions,
and document both the proof and its limits.

## Why is the upstream commit pinned?

Reproducibility. `scripts/lib.sh` records `SHIRUDO_REF`; `make bootstrap` checks
out that commit. The kernel artifact is pinned by the upstream script's run ID
and SHA-256. Review changes before moving the pin.

## How many VMs can one operator protect?

There is no fixed number. One operator/team/key can sign for many targets; each
target pulls independently. The practical limit comes from registry load,
collector load, per-target resources, and kernel attach points. See
[Setup and multiple targets](setup-and-scaling.md#8-capacity-how-many-vms-can-one-setup-serve).

## Do I need one operator per VM?

No. The operator is a role, not a per-target service, and it keeps no inventory
`[docs]`. You do need to provision, enroll, attest, back up, and monitor each VM.

## Can I clone a VM target?

A golden target image can be a provisioning shortcut, but each VM needs its own
TPM/vTPM and attestation identity. Do not copy one VM's TPM state to another.
See [A golden image for VM targets](setup-and-scaling.md#5-a-golden-image-for-vm-targets).

## Can I run Shirudo in Kubernetes?

The node can be a target; a pod is not. Run Shirudo commands on the host, not in
a container, and use a network plugin that does not need BPF `[docs]`. A managed
cluster that does not let you replace the node kernel or boot chain cannot host a
standard target `[inference]`.

## Can I run a target in a container?

No. A container shares the host kernel and cannot provide its own kernel, TPM, or
measured boot `[inference]`. The target is the host/VM. See
[Deployment environments](environments.md).

## Can I use a public cloud VM?

Only if the provider gives you a vTPM and a measured boot path with a custom
kernel/UKI you control `[inference]`. Verify before deploying; do not fake a TPM
or skip measured boot.

## What is Shirudo useful for?

Blocking a vulnerable kernel path while a fixed kernel rolls out, hardening attack
surface a workload does not need, sandboxing containers/Pods, runtime observability,
and TPM-backed proof of what a target runs `[docs]`. See
[Use cases and security boundaries](use-cases-and-security-boundaries.md).

## What can bypass Shirudo?

A kernel exploit or a kernel module signed by a trusted key bypasses checks made
inside that kernel; a compromised signing key or operator host can sign code every
target accepts; a registry can withhold or replay signed content; and a signature
does not prove a shield is correct `[docs]`. The full list is in
[Use cases and security boundaries](use-cases-and-security-boundaries.md#5-what-can-bypass-or-weaken-the-boundary).

## Can I test multiple VMs?

Yes: `make e2e-multi` runs the same proof on independent VMs, each with its own
vTPM and evidence. The multi-VM proof copies the artifact over 9p. A separate
`make e2e-registry` builds a signed `.bee`, pushes it to a local OCI fixture,
and has two targets install it. It uses a direct OCI tag install; signed-index
subscription is not exercised by that proof. See [Multi-VM E2E lab](multi-vm-poc.md)
and [Local OCI registry E2E](registry-e2e.md).

## Does `make e2e-registry` prove the signed index works?

`make e2e-registry` alone does not. It pushes the package **and** a signed
repository index, then serves both, but the target installs by direct OCI tag.
It proves OCI pull, package install, loader enforcement, uninstall, and TPM
evidence. For the signed-index path, run `make e2e-registry-index`; that proof
activates a signed config image, runs `bpm repo update`, installs by repository
name, upgrades through the repository service, and refuses a tampered index. It
still covers one target and one repository, not fleet rollout.

## Is the registry fixture secure enough for production?

No. It is an HTTP fixture with no authentication, running inside the lab
container; the host port is not published. It is a test fixture, not a
production registry. See [Local OCI registry E2E](registry-e2e.md).

## Is Shirudo open source?

Yes. The upstream repository is BSD-2-Clause; BPF programs are dual-licensed
BSD/GPL `[repo]`. The code and `Documentation/` are authoritative for behavior;
the announcement is context `[repo]`.

## Who sets the rules?

The upstream project defines the technical contract: kernel ABI, signed-loader
admission, TPM measurement, artifact formats, and units `[docs]`. You define the
deployment policy on your operator host: key custody, what to sign, registry,
tree, labels, rollout, and monitoring. The kernel and TPM enforce the result
`[docs]`. See [How Shirudo works end to end](end-to-end-process.md).

## What should I read next?

- [Shirudo explained simply](explained-simply.md)
- [Glossary](glossary.md)
- [Reading the E2E log](reading-the-e2e-log.md)
- [Selectable cases](cases.md)
- [Verification](verification.md)
- [Architecture](architecture.md)
- [Operations](operations.md)
- [Setup, usage patterns, and multiple targets](setup-and-scaling.md)
- [Deployment environments and readiness](environments.md)
- [How Shirudo works end to end](end-to-end-process.md)
