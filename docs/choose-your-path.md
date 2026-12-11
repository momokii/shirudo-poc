# Choose your path

This lab has one core proof and several optional deeper proofs. Pick by what
you want to understand, not by how many commands you can run.

If you are new, do **Path 1** first. Everything else can wait.

## Path 1 — “Show me the core proof” (10–20 minutes)

```bash
bash shirudo-lab bootstrap
bash shirudo-lab image
bash shirudo-lab up
bash shirudo-lab e2e
```

You get one disposable VM, one signed shield, a blocked reproducer, a restored
state, and TPM evidence.

Read next:

- [Start here](start-here.md) — the guided version of this path;
- [Reading the E2E log](reading-the-e2e-log.md) — what each phase means;
- [What Shirudo can and cannot protect](expectations.md) — the honest boundary.

**Do not start with the advanced proofs below.** They assume you have seen the
core result.

## Path 2 — “Show me what must be refused”

```bash
bash shirudo-lab e2e-registry-negative
```

This is the fail-closed lesson:

- a rogue signer is refused;
- a tampered package is refused;
- a wrong unload is refused while the shield stays active;
- the good package still works.

Read: [Registry negative tests](registry-negative.md).

Why this path: it teaches the difference between “the command failed” and “the
target stayed in the safe state.”

## Path 3 — “Show me delivery through a registry”

```bash
bash shirudo-lab e2e-registry --targets 2
```

A signed package is pushed to a local OCI fixture and pulled by targets. This is
still a **direct tag** install, not the automatic repository path.

Read: [Local OCI registry E2E](registry-e2e.md).

## Path 4 — “Show me HTTPS and credentials”

```bash
bash shirudo-lab e2e-registry-tls
```

A local TLS proxy with Basic auth sits in front of the fixture. The proof also
shows that missing credentials and a wrong CA are refused.

Read: [Registry TLS and Basic auth](registry-tls.md).

This is an infrastructure lesson, not the first Shirudo lesson.

## Path 5 — “Show me how automatic updates work”

```bash
bash shirudo-lab e2e-registry-index
```

A signed config image gives the target a repository definition. The target
verifies the signed index, installs by repository name, upgrades through the
repository timer, and refuses a tampered index.

Read:

- [Signed index, explained](signed-index.md) — the package-manager analogy;
- [Signed-index delivery E2E](registry-index.md) — exact cases and evidence.

This is the richest advanced path. It is also the easiest to misread, so read
the concept page before the log.

## Path 6 — “I am evaluating Shirudo, not the lab”

Read, in this order:

1. [Use cases and security boundaries](use-cases-and-security-boundaries.md)
2. [What Shirudo can and cannot protect](expectations.md)
3. [Security](security.md)
4. [Using Shirudo in a real deployment](using-shirudo.md)
5. The official [deployment checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html)

Run the lab only after you know what the lab does **not** prove.

## Path 7 — “I want to understand the mechanism”

- [Concepts: eBPF, LSM, TPM, boot](concepts.md)
- [How Shirudo works end to end](end-to-end-process.md)
- [Glossary](glossary.md)
- [Architecture](architecture.md)

## What is intentionally not a lab path

These need a dedicated host, hardware, or runner:

- physical TPM 2.0 passthrough and production Secure Boot;
- production UKI validation;
- arm64/multi-arch;
- fleet collector/SIEM;
- hosted KVM CI;
- mTLS/client certificates.

They are documented as boundaries, not hidden as missing commands. See
[What Shirudo can and cannot protect](expectations.md) and
[Use cases and security boundaries](use-cases-and-security-boundaries.md).

## The rule

> A richer lab is not a longer command list. It is a clearer path from one
> question to one proof, with an explicit statement of what the proof does not
> show.
