# Shirudo explained simply

_For engineers who are comfortable with Linux and Docker but do not work in
security every day. No cybersecurity background is required._

Shirudo is a pre-release eBPF live-patching platform from OpenAI and Cisco
`[docs]`. This page explains the idea in everyday language. The
[official documentation](https://docs.shirudo.dev/) remains authoritative.

> Analogies here are explanatory, not formal definitions. Claims about Shirudo
> carry `[docs]`, `[repo]`, or `[inference]` markers like the rest of this
> repository.

## The problem in one minute

A kernel bug is fixed in the Linux source tree. The fix is public, but every
machine in a fleet still has to receive, install, and reboot into a new kernel.
That can take days or weeks. During that gap, an attacker can read the public
fix and try the bug on machines that have not updated yet `[docs]`.

Shirudo shortens the gap. It sends a small **signed program** to a running
kernel. The program can refuse the dangerous operation while the normal kernel
update is still being rolled out `[docs]`.

## The three ideas

### 1. A small patch, not a new kernel

The unit is called an **upatch**. In the lab it is a small BPF program plus a
loader and some metadata, packed and signed `[docs]`. Shirudo also supports Java
agent upatches, which carry a jar and no loader; they are signed and measured
too `[docs]`. This guide describes the BPF path. You can think of an upatch as
a signed parcel:

- the **operator** writes the program and signs it;
- the **target** receives it and checks the signature;
- the kernel runs the program at a chosen hook point.

The kernel is not rebooted. The normal kernel update is still the long-term fix;
the upatch covers the gap `[docs]`.

### 2. A bouncer for kernel code

Giving everyone the ability to load kernel programs would be dangerous. If root
can load arbitrary BPF, an attacker who gains root can hide, trace, or remove
the mitigation `[docs]`.

Shirudo adds an admission rule: after `shirudo init`, the kernel accepts BPF from
userspace only through a **signed loader** whose certificate is in a sealed
keyring `[docs]`. Think of a bouncer that checks a signed delivery note before
letting the parcel into the building. The private signing key stays on the
operator, never on the target `[docs]`.

### 3. A tamper-evident receipt

A target has a **TPM 2.0**, a small security chip (or software emulator) that can
keep measurements and sign a receipt. Every load and unload of an upatch extends
a TPM register and appends an eventlog record `[docs]`.

The operator asks the target for a quote and verifies it **offline**. The
operator does not have to trust the target's own status report `[docs]`. Think of
a notary stamp on a logbook: you can check the stamp later without asking the
building to vouch for itself.

The important limit: this proves **where the code came from and that it was not
changed**, not that the code is a correct mitigation. The project states this as
"provenance, not correctness" `[docs]`.

## The cast

| Term | Plain meaning | Analogy |
|---|---|---|
| **Operator** | Host with the private signing key; builds, signs, publishes, verifies evidence | Author and publisher |
| **Target** | Linux machine with TPM 2.0 that verifies and enforces the code | Recipient with a notary |
| **Upatch** | Signed BPF loader + payload + metadata | Signed parcel |
| **Signed loader** | Small program that performs the load inside the kernel; signing it covers the bytes the kernel checks | Delivery note that cannot be swapped |
| **TPM** | Chip that records measurements and signs quotes | Notary |
| **Attestation** | Operator verifies the TPM's quote and the register value offline | Checking the notary's stamp |
| **CVE** | A publicly assigned identifier for a known vulnerability | Case number |
| **Reproducer / probe** | Small program that exercises the vulnerable path for testing | Crash-test dummy |

## The flow in one picture

```mermaid
flowchart LR
    O["Operator\nbuilds and signs"] -->|"signed upatch"| T["Target\nverifies and loads"]
    T --> K["Kernel\nrefuses the bad operation"]
    T --> P["TPM\nrecords the change"]
    P --> E["Operator\nverifies the receipt offline"]
```

In this lab the operator and the QEMU host live in one Docker container; the
target is the guest VM. The container is not the target.

## Why the target is a virtual machine

A Docker container shares the host's Linux kernel. Installing packages inside a
container does not give it a different kernel. Shirudo requires a **bpf-next
kernel with the signed-loader ABI and carried patches**, plus TPM 2.0 and a
measured boot chain `[docs]`. A normal container cannot provide those
`[inference]`.

Think of a container as a room in a shared house: it has its own furniture, but
the foundation is the host's. Shirudo needs a different foundation, so the lab
boots a small virtual machine with its own kernel. Docker is used as the
workshop and the place that runs QEMU, not as the target.

## What the experiment tests

This is a **mitigation test**, not a kernel upgrade. The target is
CVE-2026-31431: a failed `algif_aead` decrypt can write back into page-cache
pages it does not own when those pages arrive through a zero-copy splice
`[repo]`. The signed upatch under test refuses that specific
`MSG_SPLICE_PAGES` path while leaving ordinary copying AF_ALG use working `[repo]`.

In plain terms:

```text
before:  the vulnerable path is reachable
loaded:  the signed fix refuses that path
unload:  the path is reachable again
```

That is why the log says “before / loaded / unloaded”, not simply “unsafe /
safe”. The fix is temporary mitigation for a running kernel; the real fix is
still the kernel update.

## What this PoC does, step by step

1. **Build the workshop.** A Docker image gets the compiler, OpenSSL, QEMU,
   swtpm, and the upstream checkout.
2. **Boot a disposable target.** QEMU starts a guest with the bpf-next test
   kernel and a software TPM (`swtpm`).
3. **Build and sign an upatch.** The operator compiles a small BPF program for
   CVE-2026-31431, signs the loader, and creates an unload directive.
4. **Attack before the shield.** The upstream reproducer runs as the ordinary
   `nobody` account. It reaches the vulnerable path and prints `SAFE` (or
   `BROKEN` on a kernel that shows corruption); the
   precise probe prints `SPLICE_OK`.
5. **Load the shield.** `shirudo-runtime upatch load` asks the kernel to verify
   the signature. The kernel accepts it, attaches the LSM program, pins it, and
   extends the TPM register.
6. **Attack after the shield.** The same reproducer now prints `BLOCKED`; the
   precise probe prints `SPLICE_BLOCKED`.
7. **Remove the shield.** The signed unload directive removes it and records the
   unload. The reproducer and probe return to `SAFE` and `SPLICE_OK`.
8. **Check the receipt.** The operator asks for TPM evidence and verifies it
   offline. The verdict is `ok`.

## What the words in the output mean

| Word | What it means |
|---|---|
| `SAFE` | The reproducer reached the vulnerable path and the page cache was not corrupted. The path is reachable, but this kernel did not show corruption. |
| `BROKEN` | The reproducer reached the path and detected page-cache corruption. The upstream test accepts this as "the path is reachable" too. |
| `BLOCKED` | The shield refused the AF_ALG/splice path. |
| `SPLICE_OK` | The precise probe was allowed to perform the zero-copy splice. The vulnerable precondition was accepted. |
| `SPLICE_BLOCKED` | The shield refused the splice, while the ordinary copying `sendmsg` still worked. |
| `signed loader accepted` | The kernel verified the signature against the sealed keyring. |
| `measured` | The load or unload extended the TPM register and appended an eventlog record. |
| `verdict: ok` | The operator's offline check passed: nonce, attestation key, quote, register, eventlog replay, and state. |

`SAFE` before the shield is not a failure, and it is not a claim that the VM is
safe. It means this run reached the vulnerable path without changing the page
cache; `SPLICE_OK` is what proves the path is reachable. `BLOCKED` only appears
after the signed shield is loaded.

## What this proves, and what it does not

**Proves, on the disposable test VM:**

- a signed upatch loads into a running bpf-next kernel;
- an unprivileged user can reach the vulnerable path before the shield;
- the same path is refused after the shield;
- the TPM records the load and unload;
- the operator verifies the evidence offline;
- unloading restores the original path.

**Does not prove:**

- a production UKI, a physical TPM, or a production kernel;
- a full exploit chain, privilege escalation, or workload-wide protection;
- fleet delivery through a production OCI registry or upatch tree; the lab's
  `make e2e-registry` covers a direct OCI tag install from a local fixture;
- long-running stability or performance;
- that the shield is a correct mitigation. The signature proves origin and
  integrity, not correctness `[docs]`.

## Is it safe to try?

The target is a disposable guest. The signing key is a throwaway test key. Do
not use production keys, do not point the lab at production, and remember that
the container is `--privileged` for `libguestfs`. See
[Security](security.md) for the full guardrails.

## Where to go next

- [Glossary](glossary.md) — every term used in this repository.
- [FAQ](faq.md) — short answers to common questions.
- [Verification](verification.md) — the exact commands and expected output.
- [Architecture](architecture.md) — the technical topology and trust chain.
- [Shirudo context](shirudo-context.md) — a more detailed, source-linked summary.
- [How Shirudo works end to end](end-to-end-process.md) — ownership, open-source rules, sources, and diagrams.
- [Concepts](concepts.md) — BPF, the verifier, LSM, fmod_ret, TPM, and measured boot, with diagrams.
- [Reading the E2E log](reading-the-e2e-log.md) — what “before unsafe, after safe” looks like, line by line.
- [Selectable cases](cases.md) — precise, broad, detector, Java, and sandbox cases, with honest status.
- [What Shirudo can and cannot protect](expectations.md) — best case, conditions, and non-guarantees.
- [Use cases and security boundaries](use-cases-and-security-boundaries.md) — what it is for, when it is not a fit, and where it stops.
- [Multi-VM E2E lab](multi-vm-poc.md) — prove the same upatch on several targets.
- [Components](components.md) — every piece of a Shirudo deployment and what it does.
- [Using Shirudo in a real deployment](using-shirudo.md) — operator/target/app roles and the production checklist.
- [Setup, usage patterns, and multiple targets](setup-and-scaling.md) — what to set up, multiple VMs, capacity, and canary rollout.
- [Deployment environments and readiness](environments.md) — where a target can run, and what to prepare.
- [Authoring with an agent](agent-authoring.md) — how an agent drafts and tests an upatch, and where a human signs.
