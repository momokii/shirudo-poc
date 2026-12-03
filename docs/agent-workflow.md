# Agent workflow

> For the concrete authoring loop, commands, and upstream agent skills, read
> [Authoring with an agent](agent-authoring.md). This page is the high-level
> role map.

This page places AI agents in the Shirudo workflow. It distinguishes what the
product ships from the operator-side process that people and agents run around
it.

## Where agents fit

```mermaid
flowchart LR
    Signal["CVE feed, telemetry,\nexposure data"] --> Agent["AI agent\nproposes BPF C"]
    Agent --> Review["Human review\n+ exploit/workload test"]
    Review --> Sign["Operator signs\nML-DSA-87 (human-held key)"]
    Sign --> Publish["Publish package\n(local share or registry)"]
    Publish --> Target["Target loads\nsigned upatch"]
    Target --> Evidence["TPM quote +\ncertification"]
    Evidence --> Monitor["Human/agent\nmonitors and decides"]
    Monitor -->|"regression or new CVE"| Agent
```

The agent is on the **operator side**. It can read advisories, inspect kernel
source, draft BPF C, suggest a hook, and prepare a test. It does not run inside
the target and it does not hold the signing key.

## What the product actually ships

The target is agentless: no daemon, no listening socket, no control plane
`[docs]`. The systemd units on a target are one-shot services started by timers;
they pull packages, export telemetry, and reconcile state `[docs]`. They do not
write code, decide that an attack is happening, or generate shields `[docs]`.

The OpenAI announcement's "guardian agent" diagram describes an intended
operator-side division of labour, not a shipped runtime component `[docs:openai]`.
The documentation itself contains no guardian agent; the target remains
agentless `[docs]`. Treat the diagram as a workflow sketch `[inference]`.

## Human control points

1. **Signing key.** The signature is the meaningful approval gate. A loop that
   signs automatically has no human approval left `[docs]`.
2. **Exploit and workload validation.** The shipped `kernel-cve` manifest marks
   artifacts `source_derived_unvalidated`; the author must test the exploit and
   the legitimate workload `[repo]`.
3. **Enforcement decision.** A technician or security team decides what gets
   deployed `[docs:openai]`.
4. **Rollback.** An unload directive is signed and measured; deciding when to
   unload is an operator decision `[docs]`.

## Guardrails for agent-authored shields

- Keep the signing key in human hands. Do not let an agent sign or publish
  without review.
- Test on the kernel that will run the upatch. A distro backport can move the
  code or change the attach site `[docs]`.
- Prefer an LSM hook where one covers the operation; `fmod_ret` runs can be
  skipped `[repo]`.
- State what the upatch refuses, what error userspace sees, and what remains
  unprotected in the package README `[repo]`.
- Do not claim correctness from a signature. The signature proves origin and
  integrity, not that the mitigation works `[docs]`.

## This lab's agent boundary

The lab's `AGENTS.md` tells coding agents how to work in this repository. The
E2E script is the acceptance test: an agent may edit scripts or docs, but it must
run `make lint` and the matching proof (`make e2e`, `make e2e-multi`, or
`make e2e-registry`) and report the actual output. The lab never gives an agent
a production key or a production target.
