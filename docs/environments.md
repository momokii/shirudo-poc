# Deployment environments and readiness

This page helps you choose **where** a Shirudo target can run and what you must
prepare in that environment. It is production-oriented but not a copy-paste
installer. The official [deployment checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html)
and [system requirements](https://docs.shirudo.dev/operate/plan/system-requirements.html)
are authoritative.

> The `make e2e` lab is a single disposable VM with a test key and `swtpm`. It is
> not a production environment. See [Lab vs production](using-shirudo.md#9-lab-vs-production).
> For ownership and the general process, see
> [How Shirudo works end to end](end-to-end-process.md).

## 1. The one rule

A Shirudo **target** must be a Linux machine or VM that provides all of these
`[docs]`:

- a bpf-next kernel with the signed-loader ABI and Shirudo's carried patches;
- TPM 2.0 through the kernel resource manager, `/dev/tpmrm0`;
- a measured boot chain: signed UKI, Secure Boot, dm-verity images;
- systemd 256 or newer and a dracut systemd initrd;
- root access to run the target commands.

A container is **not** a target. It shares the host kernel and cannot provide a
different kernel, boot chain, or TPM `[inference]`. A Kubernetes **pod** is not a
target. The target is the node/host `[inference]`.

```mermaid
flowchart TD
    A["Linux host or VM?"] -->|No| X["Not a Shirudo target"]
    A -->|Yes| B["TPM 2.0 / vTPM?"]
    B -->|No| X
    B -->|Yes| C["bpf-next kernel + signed UKI?"]
    C -->|No| X
    C -->|Yes| D["Target"]
    D --> E["Run target commands on the host"]
    D --> F["Application remains separate"]
```

This is the short version. A container or pod fails at the first question because
it shares the host kernel `[inference]`.

## 2. Environment matrix

| Environment | Can be a target? | Why | Recommended use |
|---|---|---|---|
| **Linux laptop/desktop + QEMU** | Lab only | KVM test VM; not a measured production boot | Learn, test upatches, reproduce a CVE |
| **Bare-metal Linux** | Yes | Full control of kernel, TPM, UKI, Secure Boot, boot order | Best fit for production control `[inference]` |
| **Private cloud / on-prem VM** | Yes, if it has a vTPM and measured boot | The VM needs its own TPM and boot chain | Golden image + per-VM vTPM + canary `[inference]` |
| **Public cloud VM** | Conditional | The provider must expose a vTPM and allow the required kernel/UKI/Secure Boot path | Verify provider support before committing `[inference]` |
| **Kubernetes node** | The node may be a target; the pod is not | Containers share the node kernel; target commands run on the host | Prepare the node image, not the app pod `[inference]` |
| **Container / pod as target** | No | Shares host kernel; no own TPM/boot chain; target commands in a container may fail | Use a host/VM target `[docs]` |
| **Edge device** | Yes, if TPM + measured boot + update path exist | Physical/remote update and rollback constraints | Canary, local recovery, backup `[inference]` |
| **macOS / Windows host** | Not a target; use a Linux VM | Shirudo builds and runs on Linux only | Lima/Linux VM for the operator and test target `[docs]` |

The architecture status is also uneven `[docs]`:

| Architecture | Status |
|---|---|
| x86-64 | CI builds and boots the test VM; first choice for production `[docs]` |
| arm64 | CI runs host tests; the test VM runs locally; validate per deployment `[docs]` |
| riscv64 | Code builds, but **no target has booted**; not ready for production `[docs]` |

## 3. Readiness checklist

Use this before you call an environment "ready". Items are from the official
[system requirements](https://docs.shirudo.dev/operate/plan/system-requirements.html),
[hardening checklist](https://docs.shirudo.dev/operate/plan/hardening.html), and
[boot integration](https://docs.shirudo.dev/operate/deploy/boot-integration.html).

### Architecture and kernel

- [ ] Architecture is x86-64, arm64, or riscv64; for production, prefer x86-64
      until your architecture is validated `[docs]`
- [ ] bpf-next kernel with the signed-loader ABI and the carried patches
      (`tpm_command`, BPF LSM xattr, sleepable inode hooks, trusted
      `dentry->d_parent`, `mm_read_access`, x86-64 ftrace fix) `[docs]`
- [ ] `CONFIG_BPF_SYSCALL`, `CONFIG_BPF_JIT`, `CONFIG_BPF_LSM` with `bpf` in
      `CONFIG_LSM`, `CONFIG_DEBUG_INFO_BTF`, `CONFIG_KEYS`, asymmetric keys,
      PKCS#7, dm-verity, and the dm-verity root-hash signature `[docs]`
- [ ] `shirudo init --check-only` accepts the kernel's BTF and LSM hooks `[docs]`

### TPM and boot

- [ ] TPM 2.0 exposed as `/dev/tpmrm0`, with a `device:` TCTI `[docs]`
- [ ] SHA-256 PCR bank; PCRs 9 and 11 available; NV index `0x01818E00` free `[docs]`
- [ ] RSA-3072 primary keys and ECC P-256 primary keys supported `[docs]`
- [ ] Endorsement key (RSA-2048 or ECC P-256) and endorsement hierarchy
      authorization value known `[docs]`
- [ ] Owner-hierarchy authorization, if set, stored in `tpm.owner_auth` `[docs]`
- [ ] Signed UKI with `systemd-stub`, Secure Boot, and measured boot `[docs]`
- [ ] `systemd` 256 or newer; dracut `systemd`, `systemd-initrd`, and
      `systemd-pcrextend`/`systemd-pcrphase` modules `[docs]`
- [ ] Kernel command line has `bpf.keyring_unsealed=1` and
      `dm_verity.keyring_unsealed=1` `[docs]`
- [ ] Hibernation/resume and kexec are disabled or controlled `[docs]`
- [ ] Secure Boot keys, module signatures, lockdown, and IOMMU reviewed `[docs]`
- [ ] `/var/lib/shirudo` is writable under `/sysroot` in the initrd and its
      filesystem supports security xattrs `[docs]`

### Target userspace and network

- [ ] Root can run `shirudo`; `CAP_IPC_LOCK` or a large `RLIMIT_MEMLOCK` is
      available `[docs]`
- [ ] No other task adds keys to or restricts the `.bpf`/`.dm-verity` keyrings
      before `shirudo-initrd.service` `[docs]`
- [ ] Target commands run on the host, not in a container; a container with a
      seccomp profile cannot run them `[docs]`
- [ ] Outbound access to the OCI registry, collector, or S3 endpoint; TLS 1.3
      with hybrid ML-KEM is preferred `[docs]`
- [ ] No inbound listener is required; the target is agentless `[docs]`

### Operations

- [ ] Registry, index, and tree strategy; no mirror/fallback list `[docs]`
- [ ] Canary target/registry before the fleet `[docs]`
- [ ] Per-target attestation (AK/EK, nonce, expected PCR/register/config root)
      `[docs]`
- [ ] Backup of `/var/lib/shirudo` and operator keys/artifacts `[docs]`
- [ ] Upgrade procedure with the previous UKI kept as a boot entry `[docs]`
- [ ] Incident procedure for a `tampered` target `[docs]`

## 4. Recommended setup by environment

### Bare metal

Best when you control the firmware and boot chain `[inference]`.

```text
Physical TPM 2.0
Secure Boot keys under your control
Signed UKI with the Shirudo initrd
bpf-next kernel with the carried patches
Target package + dracut
Registry + canary + fleet
Per-host attestation and backup
```

- Use a dedicated operator host or a controlled build/signing environment; keep
  the private key off the targets `[docs]`.
- Label hosts by environment and role, not by a unique per-host ID, unless you
  intentionally build a per-host config image `[inference]`.
- Keep a rescue boot path and the previous UKI `[docs]`.

### Private cloud / on-prem VM

A VM can be a target if it has its own vTPM and a measured boot path
`[inference]`.

- Build a golden target image with the kernel, UKI, target package, dracut, and
  unit drop-ins `[inference]`.
- Give each VM its own vTPM/TPM state. Do not copy one VM's TPM state to another
  `[inference]`.
- Treat the hypervisor as part of the trust environment. If it is compromised,
  the guest's evidence is not trustworthy `[inference]`.
- Use vTPM-backed attestation and per-VM enrollment; do not assume a cloned VM
  inherits a valid attestation identity `[inference]`.

### Public cloud VM

This is **conditional** `[inference]`.

Before deploying, verify with the provider:

- the VM offers a vTPM 2.0 (or a TPM device) and measured boot;
- you can boot a custom bpf-next kernel and a signed UKI;
- Secure Boot keys and the boot chain are under your control;
- the provider does not replace or measure the boot chain in a way that breaks
  your PCR expectations;
- you can attach the required disk layout and keep `/var/lib/shirudo` backed up.

If the provider cannot expose a vTPM and a custom measured boot path, it cannot
host a target as described by the official requirements `[inference]`. Do not
fake a TPM or skip the measured boot; that changes what the attestation means.

### Kubernetes

The **node** can be a target; a **pod** is not `[inference]`.

Official interoperability notes `[docs]`:

- Run Shirudo commands on the host, not in a container. A container with a
  seccomp profile cannot run them.
- BPF-based network plugins (Cilium and similar) cannot load their programs on an
  enforcing target. Use a network plugin that does not need BPF.
- Container runtimes and systemd use BPF device programs; their loads are
  refused. Test your runtime's behavior on an enforcing target.
- A bpffs mounted with `delegate_cmds=` gives a container nothing; pins are
  refused.

Practical pattern `[inference]`:

```text
Kubernetes node = target
  ├── custom kernel + signed UKI + target package
  ├── non-BPF CNI
  ├── Shirudo commands run on the node/host
  └── application pods unchanged
```

Managed clusters often do not let you replace the node kernel or boot chain; check
that first. If you cannot control the node image, use a separate VM target
`[inference]`.

### Containers

A container is not a target `[inference]`. The target needs its own kernel, TPM,
and measured boot. The lab runs its operator/QEMU host in a privileged container,
but the target is the guest VM.

- Target commands must run on the host, not in a container `[docs]`.
- Operator commands can run in a controlled build environment, but production
  key custody should be a deliberate decision; a container is not automatically
  a secure signing environment `[inference]`.
- A registry and a telemetry collector are good container workloads `[inference]`.

### Edge

An edge device can be a target only if it has a TPM, a controlled boot chain, and
a practical recovery path `[inference]`.

- Plan for physical access, power loss, and intermittent connectivity.
- Keep a local recovery/previous UKI and a backup of `/var/lib/shirudo`.
- Use a canary group before the fleet.
- Treat a lost or stolen device as a key/identity incident, not just a hardware
  replacement. The TPM and disk state matter `[inference]`.

### Development, staging, and production

- Use separate signing keys, config images, and registries for production
  `[inference]`.
- Do not put production keys in a lab or developer environment `[docs]`.
- Run the same artifacts through staging and production, with different
  configuration `[inference]`.
- Use a canary target and verify attestation before the fleet `[docs]`.
- Keep production and staging targets separately labeled and configured
  `[inference]`.

## 5. What the lab actually uses

| Area | Lab |
|---|---|
| Host | Ubuntu 24.04, Docker, `/dev/kvm` |
| Operator | Same container, throwaway test key |
| Target | QEMU guest, CI bpf-next kernel, `swtpm` |
| Boot | Test initrd, no production UKI/Secure Boot |
| Delivery | Local 9p share; `make e2e-registry` adds direct OCI tag install |
| Application | Upstream CVE reproducer |
| Attestation | Test nonce/certificates, `verdict: ok` |

The lab proves the mechanism. It does not prove a production environment. See
[Verification](verification.md) and [Setup and multiple targets](setup-and-scaling.md).

## 6. Anti-patterns

- **Container as target.** It shares the host kernel; the target needs its own
  kernel, TPM, and boot chain `[inference]`.
- **Pod as target.** The target is the node; target commands run on the host
  `[docs]`.
- **Stock distro kernel.** Shirudo needs the bpf-next ABI and carried patches
  `[docs]`.
- **No TPM / fake TPM.** Every target needs TPM 2.0; there is no mode without it
  `[docs]`.
- **No measured UKI/Secure Boot.** A production target needs the measured boot
  chain `[docs]`.
- **Copied TPM state between VMs.** Do not duplicate the attestation identity
  `[inference]`.
- **BPF-based CNI on a Kubernetes target.** It cannot load its programs `[docs]`.
- **Running target commands in a container/pod.** They may fail or lose the
  required authority `[docs]`.
- **Production key in the lab.** Use a throwaway key `[docs]`.
- **Relying on Shirudo for inventory.** It has no fleet inventory or scanner
  `[docs]`.
- **Assuming labels re-apply skipped tree operations.** Skipped operations stay
  skipped `[docs]`.

## 7. References

- [System requirements](https://docs.shirudo.dev/operate/plan/system-requirements.html)
- [Hardening checklist](https://docs.shirudo.dev/operate/plan/hardening.html)
- [Interoperability](https://docs.shirudo.dev/operate/plan/interoperability.html)
- [Arch support](https://docs.shirudo.dev/contribute/arch-support.html)
- [Boot integration](https://docs.shirudo.dev/operate/deploy/boot-integration.html)
- [Deployment checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html)
- [Scalability](https://docs.shirudo.dev/operate/plan/scalability.html)
- [Overhead](https://docs.shirudo.dev/operate/plan/overhead.html)
- [Quickstart on macOS](https://docs.shirudo.dev/start/quickstart-macos.html)
- [Setup and multiple targets](setup-and-scaling.md)
- [Using Shirudo in a real deployment](using-shirudo.md)
