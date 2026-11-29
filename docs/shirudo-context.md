# Shirudo context

> For the plain-language version, read [Shirudo explained simply](explained-simply.md)
> first. This page is the source-linked summary for readers who want the
> technical wording.

This page explains what Shirudo is, in the terms the lab uses. It is a
shortened, source-linked version of the upstream documentation; the official
pages remain authoritative.

## In one sentence

Shirudo delivers signed BPF programs to a running Linux kernel, admits only
signed loaders, and measures every load so an operator can verify provenance
offline `[docs]`.

## The problem

A kernel fix reaches a fleet only after every machine boots a kernel that
carries it. The fix is public long before that, and an attacker who reads the
patch can use the bug during the gap `[docs]`.

BPF can close the gap: a program attached to an LSM hook or a vulnerable kernel
function can refuse the dangerous call without a reboot `[docs]`. The same
capability is also a liability: if root can load arbitrary BPF, an attacker
who gains root can hide, trace, or detach the mitigation `[docs]`.

Shirudo therefore provides two things at once:

| Half | Question |
|---|---|
| Delivery | How does a mitigation reach a running kernel without a reboot? |
| Admission control | Why is only the operator's signed code allowed to do that? |

## Core terms

| Term | Meaning |
|---|---|
| **upatch** | A signed container: a BPF upatch carries a loader, payload programs, maps, attach metadata, and optional decoders; a Java upatch carries a jar and no loader `[docs]`. |
| **operator** | The host with the private signing key. It builds, signs, publishes, and verifies TPM evidence offline; it keeps no target inventory `[docs]`. |
| **target** | A Linux machine with TPM 2.0 that runs the Shirudo binary from an authenticated image, enforces signatures, and measures its BPF state `[docs]`. |
| **signed loader** | A small `BPF_PROG_TYPE_SYSCALL` program that performs the load in kernel context. Signing the loader covers the instructions and payload data the kernel verifies `[docs]`. |
| **measurement register** | A TPM NV extend index (default handle `0x01818E00`) recording every change to the loaded upatch set. Extend-only, cleared at TPM reset `[docs]`. |
| **eventlog** | An append-only per-boot log that explains each extend `[docs]`. |

The operator and target roles are detected, not configured. A development host
can hold both `[docs]`.

## Admission and measurement

After `shirudo init`, userspace may load BPF only through a signed loader whose
certificate is in the sealed `.bpf` keyring `[docs]`. The kernel's LSM programs
bracket the check; the BPF verifier still runs. A root user without the signing
key cannot load arbitrary BPF or detach the enforcement `[docs]`.

Every load and unload extends the TPM register. The operator picks a fresh nonce,
the target produces a TPM quote and a certification of the register, and the
operator verifies both offline with `attest predict` and `attest verify`
`[docs]`. The measurement proves **provenance**, not that the upatch is correct
`[docs]`.

## What Shirudo is not

These are statements from the project `[docs]`:

- It does not detect attacks. A signature proves who built the code and that it
  was not tampered with; it does not judge whether the program mitigates the bug.
- It does not run an LLM or perform inference on the target. The agentic work is
  outside the product, where engineers or agents author upatches.
- It does not ship an attack-signature database. Each upatch carries code, not a
  pattern.
- It does not run a daemon or listening socket. Every target operation is a
  one-shot CLI command or a timer.
- It does not replace kernel updates or harden the kernel by itself.
- It requires TPM 2.0 and a custom bpf-next kernel; there is no compatibility
  mode or fallback `[docs]`.

## What this lab proves

The lab uses the upstream CVE-2026-31431 reproducer and the precise splice probe
`[repo]`. It shows:

1. a signed upatch loads into a bpf-next guest;
2. an unprivileged process reaches the vulnerable path before the shield;
3. the same process is refused after the shield;
4. the TPM records the load/unload and the operator verifies the evidence;
5. removing the shield restores the original path.

It does **not** prove a full exploit chain, workload-wide effectiveness, a
production UKI, a physical TPM, fleet delivery, or long-running stability. The
test kernel and software TPM are lab fixtures `[inference]`.

## From concepts to a deployment

This page explains the product. For the roles, components, and production
checklist, read [Components](components.md) and
[Using Shirudo in a real deployment](using-shirudo.md). For the operator-side
authoring loop, read [Authoring with an agent](agent-authoring.md).

## Requirements and status

Upstream is pre-release: there are no stable releases or supported branches
`[docs]`. A target needs an x86-64 (or arm64) bpf-next kernel with the
signed-loader ABI and carried patches, TPM 2.0, and a signed measured UKI with
dm-verity images `[docs]`. The lab's kernel artifact is
`7.4-shirudo-ci-20261123`, built from `ref=bpf-next` with the required patches
`[repo]`.

## References

- What is Shirudo: <https://docs.shirudo.dev/start/what-is-shirudo.html>
- How it works: <https://docs.shirudo.dev/start/how-it-works.html>
- Operator and target: <https://docs.shirudo.dev/concepts/operator-and-target.html>
- Measurement register: <https://docs.shirudo.dev/concepts/measurement-register.html>
- Security model: <https://docs.shirudo.dev/security/security-model.html>
- Threat model: <https://docs.shirudo.dev/security/threat-model.html>
- Upstream repository: <https://github.com/shirudo-dev/shirudo>
