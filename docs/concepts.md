# Concepts: BPF, LSM, TPM, and the boot chain

This page explains the machinery Shirudo builds on, for a reader who has not
worked with kernel BPF or a TPM. It is an explanation, not a tutorial. Product
claims are marked `[docs]`; analogies and operational advice are marked
`[inference]`.

For the short definitions, see [glossary.md](glossary.md). For what Shirudo is
used for and where it stops, see
[use-cases-and-security-boundaries.md](use-cases-and-security-boundaries.md).

## 1. The one-paragraph version

The Linux kernel can run small programs that userspace hands it at run time,
without a kernel module and without a reboot. This mechanism is **BPF** (often
called eBPF, for extended Berkeley Packet Filter; the official docs call it
BPF). Shirudo uses it twice: its own enforcement is a set of BPF programs, and
every **BPF upatch** is one. A **Java agent upatch** is the exception: it carries
a signed `.jar` and no loader `[docs]`. A **TPM** is a separate security chip
that records measurements in append-only registers and signs evidence about
them. Shirudo uses the TPM to record every change to the loaded BPF set and to
let an operator verify that record offline `[docs]`. The **boot chain** ties the
two together: Secure Boot and a UKI authenticate the kernel and initrd, the
initrd starts Shirudo before the workload, and the TPM measures the result
`[docs]`.

```mermaid
flowchart LR
    A["BPF program\n(upatch)"] --> V["Kernel verifier\n(safety, not intent)"]
    V --> J["JIT\n(native code)"]
    J --> H["Hook\n(LSM, fmod_ret, tracepoint)"]
    H --> D{"allow or deny?"}
    D -->|"allow"| W["workload continues"]
    D -->|"deny"| E["operation fails"]
    T["TPM 2.0\nPCR + NV register"] -.->|"measures every load/unload"| A
    T -.->|"signs evidence"| O["operator verifier"]
```

## 2. BPF / eBPF

### What a BPF program is

A BPF program is a sequence of instructions for a small virtual machine with ten
general-purpose 64-bit registers and a read-only frame pointer `[docs]`.
Userspace passes the instructions to the kernel with the `bpf()` system call and
the `BPF_PROG_LOAD` command `[docs]`.

The kernel does **not** trust those instructions. Before accepting a program,
the **verifier** walks every path through it and tracks the type and value range
of every register and stack slot. It rejects a program that could read
uninitialized memory, access memory out of bounds, call a function it may not
call, or fail to terminate `[docs]`. A program that passes is translated to
native code by the JIT compiler `[docs]`.

> Analogy `[inference]`: BPF is like a tiny, sandboxed plugin system inside the
> kernel. The verifier is the building inspector; it checks the wiring is safe,
> not that the appliance does the right job.

### What the verifier does and does not prove

The verifier proves that a program is **safe to run in the kernel**. It does not
prove that the program does what its author meant: a program that passes can
still deny an operation it should allow, or slow down a hot path `[docs]`.
Trust in **who wrote** a program has to come from somewhere else, which is what
BPF program signing provides `[docs]`.

### Maps, helpers, and kfuncs

A program keeps state in **maps**, key-value stores that live in the kernel. A
map has a type, a key size, a value size, and a maximum number of entries
`[docs]`. Userspace reaches a map through a file descriptor; `BPF_MAP_FREEZE`
makes a map read-only to userspace for the rest of its life, while programs can
still write it `[docs]`.

A program cannot call arbitrary kernel functions. It can call **helpers**, a
fixed set with numbers in the kernel's userspace API, or **kfuncs**, kernel
functions exported to BPF and described in its type information `[docs]`.
Helpers are a stable interface; kfuncs can change or disappear between kernel
releases `[docs]`. The verifier checks every call against its prototype
`[docs]`.

### Attach points, links, and pins

Loading a program does not run it. A program runs once it is attached to a
**hook**: the entry or exit of a kernel function, an LSM hook, a tracepoint, a
kprobe, a cgroup packet path, or a netfilter hook `[docs]`. The attachment is a
kernel object of its own, a **BPF link**; when the last reference goes away, the
kernel detaches the program `[docs]`.

To make an object outlive the process that created it, userspace **pins** it in
bpffs. A pin holds a reference until it is removed; unmounting a bpffs instance
that no other mount shares drops every pin in it `[docs]`.

### LSM: the hook that can say no

Linux security modules (LSMs) provide checks at fixed points: before a file is
opened (`file_open`), before an inode is unlinked (`inode_unlink`), at the entry
of the `bpf()` system call (`bpf`), and at a few hundred other places `[docs]`.
Most hooks return an integer: `0` allows, a negative error refuses, and the
system call fails `[docs]`. A hook can only refuse what reaches it; an operation
the kernel routes past every hook cannot be denied by any LSM `[docs]`.

Several LSMs can be active at once. For each hook the kernel calls every active
LSM in order and stops at the first refusal `[docs]`. A minimal Shirudo target
can use `lsm=bpf`, which enables the BPF LSM alone; capability checks still run
first, and IMA/EVM still run last `[docs]`.

With `CONFIG_BPF_LSM` and `bpf` in the active list, the BPF LSM registers an
empty default function for nearly every hook. A `BPF_PROG_TYPE_LSM` program
attaches through a BPF trampoline with `BPF_LINK_CREATE` or
`BPF_RAW_TRACEPOINT_OPEN`; its section names the hook, as in
`SEC("lsm/file_open")` `[docs]`. A non-zero return on an integer hook refuses the
operation `[docs]`.

### fmod_ret: change a function's return

`fmod_ret` attaches a tracing program (`BPF_PROG_TYPE_TRACING`, attach type
`BPF_MODIFY_RETURN`) at the **entry** of a kernel function `[docs]`. The program
runs in a BPF trampoline. If it returns `0`, the trampoline calls the function
body; a non-zero return skips the body and supplies that value as the function's
return `[docs]`.

The kernel admits `fmod_ret` only on functions it knows are safe to skip: error
injection points, functions marked for return modification, or functions with
known error tags `[docs]`. It does not work on every function, and a call that is
already in progress is not retroactively changed `[inference]`.

The LSM path uses the same trampoline: the BPF LSM gives each hook an empty
function, and a program on an integer hook attaches as an `fmod_ret` program does
`[docs]`.

### Why signing is necessary

The verifier bounds what a program can do to the kernel, not what it decides
`[docs]`. Without a signature check, root could load a program that allows
everything, and a compromised administrator could silently replace the policy.
BPF program signing establishes who produced the code and that it was not
tampered with on the way `[docs]`. The kernel records a verdict; a security
module decides what to do with it `[docs]`.

Shirudo's design does not put a privileged service in front of `bpf()`: root
could bypass the service and call `bpf()` itself. The kernel must verify the
signature on the **same call** that loads the code `[docs]`.

### What Shirudo does with BPF

Shirudo's `bpf2` and `seal` objects hold its LSM programs. `shirudo init` loads
them with libbpf, attaches each program to its hook, and pins every link under
`/run/shirudo/bpffs`, a private bpffs mounted with mode `0700` `[docs]`. Shirudo
runs no daemon that could hold descriptors instead, so the pins are what keep
enforcement attached after init exits `[docs]`.

A **BPF upatch** carries a **signed loader**: a `BPF_PROG_TYPE_SYSCALL` program
whose instructions make the `bpf()` calls that create maps and load payload
programs. The builder signs `loader_insns || data` with ML-DSA-87 as a detached
CMS signature; the payload programs' instructions are part of that signed data
`[docs]`. The kernel verifies the signature on the loader, then the loader's
nested calls reach `bpf()` with the kernel flag set and are allowed `[docs]`.
The resulting links are pinned under
`/run/shirudo/bpffs/upatches/<name>/` `[docs]`.

A **Java agent upatch** never takes that path. It carries a jar with a
`Premain-Class`, and the target verifies its signature in userspace rather than
the kernel; the kernel never sees the payload `[docs]`. It is loaded and
unloaded by signed artifacts, measured into the register, and restored at boot
`[docs]`. The rest of this section describes the BPF path used by the lab.

## 3. TPM 2.0

### What a TPM is

A TPM is a security component: a discrete chip, a firmware TPM, or a virtual
TPM `[inference]`. It keeps keys and registers in shielded memory that only its
own commands can reach, and it never releases a private key it holds `[docs]`. A **vTPM** is a virtual TPM presented to a VM. The lab uses `swtpm`, a software
TPM, as that vTPM `[repo]`. A vTPM's guarantees depend on the hypervisor and the
host that runs it `[inference]`.

A TPM is not a network service and does not watch the application `[inference]`.
It stores measurements and signs statements about them `[docs]`.

### PCRs: append-only measurements

A **PCR** (platform configuration register) holds a digest that software can
only **extend**: the TPM replaces the value with the hash of the old value and
the new digest `[docs]`. A TPM keeps one bank of PCRs per hash algorithm,
typically SHA-1 and SHA-256; a PC Client TPM has 24 PCRs per bank `[docs]`. A TPM
reset or restart returns them to their initial values; apart from a few
resettable PCRs, nothing else does `[docs]`.

```text
PCR_new = H(PCR_old || measurement)
```

Any process that can send commands to the TPM can read the PCRs and extend the
ones the operating system uses `[docs]`. That is why the **boot chain** and the
**policy** around the measurement register matter, not just the PCR value.

Shirudo uses the SHA-256 bank only and refuses a TPM whose SHA-256 bank lacks
PCR 9 or PCR 11 `[docs]`. `attest` quotes PCRs 0–7, 9, and 11–15 by default, and
the config PCR as well when a config image is active `[docs]`.

### NV extend index: a per-boot history

Besides PCRs, a TPM has **NV indices**: storage locations defined with
`TPM2_NV_DefineSpace`. An **NV extend index** behaves like a PCR: `TPM2_NV_Extend`
sets it to the hash of the old value and the new data `[docs]`.

Shirudo's register is index `0x01818E00`. It holds one SHA-256 digest and has
attributes that include `TPM2_NT_EXTEND`, `TPMA_NV_POLICYWRITE`,
`TPMA_NV_OWNERREAD`, `TPMA_NV_AUTHREAD`, `TPMA_NV_ORDERLY`, and
`TPMA_NV_CLEAR_STCLEAR` `[docs]`. It is an NV index rather than a PCR because a
typical Linux system has no unused PCR `[docs]`.

The register records `init`, upatch loads and unloads, tree operations, and key
revocations; it clears at every TPM reset/restart `[docs]`. A new NV writer key
is created every host boot, and `init` freezes the key's unique bytes and public
modulus in Shirudo's identity map, a BPF map that cannot change for the rest of
the boot `[docs]`.

An NV index can be deleted and redefined by an owner, which would otherwise let
root start a fresh history `[docs]`. Shirudo prevents that by extending **PCR 9**
with an **anchor** that incorporates the register's Name after its first write.
Deleting and recreating the index cannot initialize it, because the write policy
requires the old PCR 9 value that already includes the anchor `[docs]`.

### Attestation: evidence, not a self-report

The TPM has two important keys:

- The **endorsement key (EK)** is the TPM's identity. The manufacturer creates it
  at production, signs a certificate for it, and stores the certificate in the
  TPM's NV memory `[docs]`.
- The **attestation key (AK)** is an ECC NIST P-256 primary key that signs quotes
  and NV certifications `[docs]`. It is a **restricted** signing key: it can only
  sign structures the TPM built itself, such as PCR quotes, which start with
  `TPM_GENERATED_VALUE` `[docs]`.

A **quote** is a TPM-signed statement about selected PCRs, bound to a
caller-supplied **nonce** `[docs]`. The nonce prevents an attacker from replaying
an old quote as if it were fresh `[inference]`. Credential activation ties the AK
to a certified TPM through the EK `[docs]`.

Shirudo collects evidence on the target and verifies it **offline** on the
operator host with `shirudo attest verify` `[docs]`. The verifier must pin the AK
name, the binding PCRs, the expected state, and the expected config root; without
those pins the evidence is not meaningful `[docs]`.

### What the TPM does not prove

- It proves what the TPM measured and signed, not that the application is
  correct or uncompromised `[docs]`.
- It depends on a trusted boot chain and a trusted TPM/vTPM `[docs]`.
- Telemetry and status are the target's own account; the TPM evidence is the
  stronger check `[docs]`.
- Some refusals move no tamper counter `[docs]`.
- The config PCR is not guarded by Shirudo; the deployment must handle it
  `[docs]`.

## 4. The boot chain

A target needs both **Secure Boot** and **measured boot**: Secure Boot keeps
unsigned code from starting; measurements let a remote verifier tell which code
did run `[docs]`.

```mermaid
flowchart TD
    F["UEFI firmware\nSecure Boot on"] --> S["shim / MOK\n(optional)"]
    S --> U["UKI\nkernel + initrd + cmdline"]
    U --> T["systemd-stub\nmeasures UKI sections"]
    T --> K["Linux kernel\n+ bpf-next patches"]
    K --> I["initrd\ndracut + shirudo init"]
    I --> R["dm-verity runtime image\n+ config image"]
    R --> W["workload"]
    T -.->|"PCR 11"| P["TPM PCRs"]
    K -.->|"PCR 9: cmdline + initrd"| P
    F -.->|"PCR 7: Secure Boot state"| P
    I -.->|"NV register + PCR 9 anchor"| P
```

A **UKI** (unified kernel image) is one PE executable that bundles the
`systemd-stub` boot stub, the kernel, the initrd, the command line, and further
sections `[docs]`. Secure Boot verifies the whole file once, so the signature
covers the initrd and command line together with the kernel `[docs]`. If the UKI
has a `.cmdline` section, `systemd-stub` ignores any command line a boot loader
passes `[docs]`.

PCR 11 is predictable: `systemd-stub` measures only the UKI's sections into it,
and boot phases such as `enter-initrd` and `leave-initrd` are measured there
`[docs]`. PCR 9 carries the initrd and the command line measured by the kernel's
EFI stub, and later the NvPCR anchors `[docs]`. PCR 7 records the Secure Boot
state and certificates `[docs]`.

Shirudo starts enforcement from the initrd, before the workload `[docs]`. It
does **not** build or sign the UKI and does **not** check the Secure Boot state
itself; the deployment enables Secure Boot, and a verifier can check PCR 7 in the
evidence `[docs]`.

The runtime image and the config image are dm-verity file systems: every block
is checked against a trusted root hash, so a read-only image cannot be changed
without detection `[docs]`. The config image is signed `[docs]`.

## 5. How the pieces fit together

```mermaid
sequenceDiagram
    participant OP as Operator host
    participant R as OCI registry
    participant T as Target
    participant K as Kernel
    participant P as TPM

    OP->>OP: build + sign upatch (ML-DSA-87)
    OP->>R: publish signed package
    T->>R: pull on a timer (no listener)
    T->>K: signed loader load
    K->>K: verify signature, verify payload, attach
    K->>P: extend NV measurement register
    T->>P: quote + nonce
    T-->>OP: evidence
    OP->>OP: verify offline (AK, PCRs, expected state)
```

The operator key is the trust anchor. The registry is untrusted storage: it can
withhold or replay signed content, but cannot forge it `[docs]`. The target is
pull-based and agentless; nothing on it listens for connections `[docs]`. The
TPM provides evidence about the target's boot and loaded set, not about the
application's behaviour `[docs]`.

## 6. Terms in one table

| Term | Plain meaning |
|---|---|
| **BPF / eBPF** | Small programs the kernel runs at defined hooks without a module or reboot `[docs]` |
| **Verifier** | Kernel check that a BPF program is memory-safe and terminates; not a correctness proof `[docs]` |
| **JIT** | Compiles verified BPF instructions to native machine code `[docs]` |
| **Map** | Kernel key-value store shared by a BPF program and userspace `[docs]` |
| **Helper / kfunc** | Kernel function a BPF program may call; helpers are stable, kfuncs are not `[docs]` |
| **Link** | Kernel object that attaches a program to a hook `[docs]` |
| **bpffs pin** | Filesystem reference that keeps a program/map/link alive after its process exits `[docs]` |
| **LSM hook** | Fixed kernel check point that can allow or refuse an operation `[docs]` |
| **BPF LSM** | LSM implementation that runs BPF programs at LSM hooks `[docs]` |
| **fmod_ret** | BPF attachment that can skip a function body and set its return value `[docs]` |
| **CO-RE / BTF** | Compile once, run on kernels with different struct layouts, using BTF type info `[docs]` |
| **UKI** | One signed PE file containing kernel, initrd, command line, and stub `[docs]` |
| **PCR** | TPM register that can only be extended with new measurements `[docs]` |
| **NV extend index** | TPM non-volatile register that behaves like a PCR but clears on reset `[docs]` |
| **Extend** | `new = H(old || measurement)` `[docs]` |
| **Quote** | TPM-signed statement about PCR values, bound to a nonce `[docs]` |
| **AK / EK** | Attestation key that signs quotes / endorsement key that identifies the TPM `[docs]` |
| **Nonce** | Fresh random value that makes a quote non-replayable `[inference]` |
| **vTPM** | Software TPM; its trust depends on the hypervisor/host `[inference]` |
| **dm-verity** | Read-only filesystem where every block is verified against a trusted root hash `[docs]` |
| **OCI registry** | Storage for signed packages and upatch trees; untrusted for integrity `[docs]` |

## 7. Where to read the primary pages

- [BPF in brief](https://docs.shirudo.dev/concepts/background/bpf.html)
- [BPF LSM](https://docs.shirudo.dev/concepts/background/bpf-lsm.html)
- [fmod_ret attachments](https://docs.shirudo.dev/concepts/background/fmod-ret.html)
- [BPF program signing](https://docs.shirudo.dev/concepts/background/bpf-signing.html)
- [CO-RE and BTF](https://docs.shirudo.dev/concepts/background/co-re-btf.html)
- [TPM 2.0 and how Shirudo uses it](https://docs.shirudo.dev/concepts/background/tpm.html)
- [Boot process and measured boot](https://docs.shirudo.dev/concepts/background/boot.html)
- [dm-verity](https://docs.shirudo.dev/concepts/background/dm-verity.html)
- [OCI registries](https://docs.shirudo.dev/concepts/background/oci.html)
- [Java agent upatches](https://docs.shirudo.dev/upatches/write/java-agents.html)
- [upatch format](https://docs.shirudo.dev/reference/formats/upatch-format.html)
- [Signed loader path](https://docs.shirudo.dev/internals/signed-loader.html)
- [Use cases and security boundaries](use-cases-and-security-boundaries.md)
