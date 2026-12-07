# Architecture

> This is the technical view. For a plain-language introduction, read
> [Shirudo explained simply](explained-simply.md) first. The
> [glossary](glossary.md) defines the terms. For the production component map
> and deployment roles, read [Components](components.md) and
> [Using Shirudo in a real deployment](using-shirudo.md).

This document describes the lab topology, the Shirudo trust chain, and the
lifecycle of a signed upatch. Claims about Shirudo are marked `[docs]`,
`[repo]`, or `[inference]`.

## 1. Lab topology

The first diagram is the lab topology, the second is the trust chain, and the
third is the upatch lifecycle. They show the same system at different levels.

```mermaid
flowchart TB
    subgraph Host["Host: Ubuntu 24.04"]
        Docker["Docker Engine\n/dev/kvm"]
    end

    subgraph Container["Container: shirudo-poc (Ubuntu 26.04)"]
        Operator["Operator toolchain\nclang 23, OpenSSL 3.5.9\nlibguestfs, tpm2-tools"]
        QEMU["QEMU/KVM"]
        subgraph Guest["Guest VM: bpf-next 7.4-shirudo-ci-20261123"]
            Runtime["/run/shirudo/runtime\nread-only dm-verity image"]
            Config["/run/shirudo/config\nsigned dm-verity image"]
            Kernel["Linux kernel\nBPF LSM + signed-loader ABI"]
            TPM["swtpm\nTPM 2.0"]
        end
    end

    Host --> Container
    Operator -->|"shirudo build\nML-DSA-87 signature"| Upatch[".upatch"]
    Upatch -->|"9p share\n/mnt/shirudo-out"| Runtime
    Runtime --> Kernel
    Kernel --> TPM
    TPM -.->|"quote + certification"| Operator
```

The host only runs Docker. The container has the operator toolchain and QEMU.
The guest is the **target**: it runs the bpf-next kernel, the Shirudo runtime
and config images, and the software TPM.

Why the target must be a VM: Shirudo requires a bpf-next kernel with the
signed-loader ABI and carried patches, TPM 2.0, and a measured boot from UKI
with dm-verity images `[docs]`. A Docker container shares the host kernel and
cannot provide those properties `[inference]`. The official quickstart uses a
QEMU test VM for this reason `[docs]`.

## 2. Trust chain

```mermaid
flowchart LR
    Key["Operator private key\nML-DSA-87"] --> Sign["Sign loader + payload"]
    Sign --> Upatch[".upatch"]
    Upatch --> Load["Target kernel load"]
    Load --> Verify["Verify signature against\nsealed .bpf keyring"]
    Verify --> Attach["Attach LSM program\nat signed site"]
    Attach --> Measure["Extend TPM NV register\n+ eventlog"]
    Measure --> Evidence["TPM quote +\ncertification"]
    Evidence --> Offline["Operator:\nattest predict + verify"]
```

The private key never reaches the target. The target holds only public
certificates and enforces the signature in the kernel for a BPF upatch `[docs]`.
A BPF upatch is a signed loader plus payload; signing the loader covers the
instructions the kernel actually verifies. A Java agent upatch is different: it
carries a jar, and the target verifies its signature in userspace `[docs]`.

The repository is untrusted in a production design: it can withhold or replay
packages, but cannot forge them `[docs]`. This lab uses a local file/9p share
for the first proof. `make e2e-registry` adds a direct OCI tag install from a
local registry fixture. `make e2e-registry-index` adds a signed config image,
signed index, and timer/service upgrade on one target; tree delivery and
fleet-scale subscription remain outside that proof.

## 3. Upatch lifecycle

```mermaid
sequenceDiagram
    autonumber
    participant O as Operator
    participant K as Target kernel
    participant T as TPM

    O->>O: Compile BPF C
    O->>O: Generate and sign loader
    O->>K: Load .upatch (local share)
    K->>K: Verify signature against sealed keyring
    K->>K: Attach LSM at signed site
    K->>K: Pin links and maps
    K->>T: Extend NV register (load)
    K-->>O: Quote + certification
    O->>O: attest predict + verify offline
    O->>K: Load unload directive
    K->>T: Extend NV register (unload)
    K->>K: Detach and unpin
```

The target has no daemon and no listening socket; every operation is a
one-shot command or a systemd timer `[docs]`. This lab runs the operator
commands through `make -C testing vm-ssh` and the target commands through
`shirudo-runtime`.

## 4. What the lab actually runs

| Step | Where | Command |
|---|---|---|
| Build operator | container | `make`, `make shirudo-build` |
| Stage kernel | container or host | `testing/vm/kernel-artifact.sh fetch` |
| Build VM bundle | container | `make -C testing vm BUILD_CONTAINER=0 LOCAL_STACK=0` |
| Build/sign upatch | container | `shirudo build` |
| Attack path | guest, `nobody` | `python3 .../cve-2026-31431-repro.py` |
| Load | guest, root | `shirudo-runtime upatch load` |
| Measure/attest | guest + container | `shirudo-runtime attest`, `shirudo attest verify` |
| Unload | guest, root | `shirudo-runtime upatch unload` |

`BUILD_CONTAINER=0` builds the VM bundle in place instead of starting a nested
Docker container. `LOCAL_STACK=0` skips the registry/backend stack; a direct
load is sufficient for the first proof.

## 5. Security boundary

- The container is `--privileged` because `libguestfs`/`virt-customize` needs
  more access than `--cap-add SYS_ADMIN` provides. This is a lab convenience,
  not a hard security boundary.
- The guest VM is the untrusted boundary. Do not run untrusted guest workloads;
  QEMU and the kernel are large attack surfaces.
- Never mount the Docker socket, cloud credentials, SSH keys, or production
  data into the container.
- The signing key is a throwaway test key. Production keys belong on an
  operator host, never in this lab.

See [Security](security.md) for the full guardrail list.
