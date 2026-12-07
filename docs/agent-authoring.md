# Authoring upatches with an agent

> This page describes the **operator-side authoring workflow**: an agent drafts
> and tests an upatch, a human reviews it, and an operator signs it. It is not an
> agent running on the target. The target is agentless.

## 1. What ships, and what does not

Shirudo does **not** run an LLM or an agent on the target. There is no daemon, no
listening socket, no model, and no inference in the target `[docs]`. The
announcement's "guardian agent" diagram is an operator-side workflow sketch, not
a shipped runtime component `[docs:openai][docs]`.

What the upstream repository does ship is guidance for coding agents `[repo]`:

- `AGENTS.md` — "Guidance for coding agents (Claude Code, Codex, and others)".
  It says the code and `Documentation/` are authoritative for what Shirudo does.
- `.agents/skills/<name>/SKILL.md` — ten skills in the `SKILL.md` format used by
  Codex and readable by Claude Code through the `.claude/skills` link. An agent
  that does not load skills reads the file instead.

| Skill | What it covers |
|---|---|
| `coding` | C style for the Shirudo tree, `util/`, commit messages |
| `testing` | Test tiers and the test VM |
| `pre-submit` | The checks CI runs before a series |
| `upatch` | Writing, building, packaging, publishing, and testing an upatch |
| `bpf-concurrency` | Upatch code whose runs share state |
| `bpf-coccinelle` | Coccinelle rules for BPF code |
| `docs` | Finding and checking the pages a change touches |
| `fuzz-target` | Adding a libFuzzer target for a parser |
| `proofs` | CBMC/Lean 4 proofs |
| `security-audit` | Auditing against the threat model and proofs |

The documentation states the model-agnostic part plainly: "The code is small and
readable, so language models can help write and review it. The signature then
proves who built it and that it was not tampered with." `[docs]`

## 2. The authoring loop

```mermaid
flowchart LR
    Signal["CVE / advisory /\ntelemetry"] --> Agent["Agent reads the\nvulnerable code"]
    Agent --> Draft["Draft BPF C\n+ README + tests"]
    Draft --> Build["shirudo build\nunload directive"]
    Build --> Test["Test on disposable\ntest VM"]
    Test --> Review["Human review\n+ exploit/workload test"]
    Review --> Sign["Operator signs\nML-DSA-87 key"]
    Sign --> Package["bpm build\nbpm push / tree append"]
    Package --> Target["Target pulls\nand loads"]
    Target --> Evidence["TPM quote +\ncertification"]
    Evidence --> Monitor["Operator/monitor"]
    Monitor -->|"regression or new CVE"| Agent
```

The agent is on the **operator side**. It does not hold the production signing
key, and it does not decide to deploy. The signature is the human approval gate.

## 3. Step by step

### 3.1 Give the agent the right inputs

A useful authoring task names:

- the CVE or advisory, and the kernel fix it relates to;
- the target kernel generation and architecture;
- the attach kind (`lsm`, `fentry`, `fmod_ret`, `uprobe`, `tp_btf`, ...);
- the operation that must be refused;
- the operations that must keep working;
- the workload or reproducer to test;
- whether the agent may build with a test key, but **not** sign for production.

### 3.2 Write the BPF program

The author writes ordinary libbpf-style BPF C: programs in `SEC()` sections,
maps in `SEC(".maps")`, types from `vmlinux.h`. The section name is the attach
point `[docs]`. Use CO-RE so field offsets resolve against the target's BTF.

The upstream `upatch` skill adds practical rules `[repo]`:

- Prefer an `lsm` hook wherever one covers the operation. The kernel can skip a
  run of an `fmod_ret` program, and the call then goes through.
- Use `fmod_ret` only for functions no LSM hook covers. On a tagged function,
  return only the errors in that function's list, as constants on separate
  paths.
- The kernel developers' own runs found that about **1 tagged function in 180**
  ended in a panic, a stall, or a lockdep report after one injected error. Test
  the workload, not only the happy path.
- Attach to the narrowest hook that sees the event. Keep the per-event cost low.
- Write a `README.md` beside the package that states what the upatch refuses,
  which error userspace sees, what must keep working, and what remains
  unprotected.

### 3.3 Build and create the unload directive

On the operator host, with the signing key available:

```bash
KEYS=/path/to/operator-keys

shirudo build shield.bpf.c \
  --keys-dir "$KEYS" \
  -o shield.upatch

PAYLOAD=$(shirudo upatch info --json shield.upatch | jq -r .payload_sha256)

shirudo build --unload shield \
  --payload-sha256 "$PAYLOAD" \
  --keys-dir "$KEYS" \
  -o shield.unload.upatch
```

The loader is signed; the kernel verifies it against the sealed `.bpf` keyring.
The unload directive is signed too `[docs]`.

### 3.4 Test on a disposable target

Load the upatch on the test VM, run the reproducer, run the workload, and unload.
Record the output, not just "it worked". The upstream `testing` and `upatch`
skills cover the test VM and the failure categories `[repo]`.

For a kernel CVE, the useful test has three states:

1. the vulnerable path is reachable before the shield;
2. the shield loads and measures;
3. the path is refused after the shield, while unrelated operations still work.

The `make e2e` lab is an example of this pattern for CVE-2026-31431.

### 3.5 Package and publish

A Beefile describes the package: name, upatch source, data generators, extra
files, and tree selectors `[docs]`. Build and publish from the operator host:

```bash
shirudo bpm build <package> --version 1.0.0 --keys-dir "$KEYS"
shirudo bpm push <package>-1.0.0.bee oci://<registry>/<namespace>
shirudo bpm tree append <package>-1.0.0.bee oci://<registry>/<tree> \
  --keys-dir "$KEYS"
```

The target pulls the signed index/tree through its timers. Directly loading a
local `.upatch` (as the lab does) is a testing shortcut, not the production
delivery path `[docs]`.

### 3.6 Human approval

Before a production signature:

- review the BPF C and the README;
- run the exploit/reproducer and a representative workload;
- check the target kernel and attach site;
- confirm the failure mode and the operations that must keep working;
- decide whether to deploy, and how to roll back.

Then the operator signs and publishes. The agent should not be the only reviewer
of its own shield.

## 4. What the agent must not do

- Do not hold or copy a production signing key.
- Do not sign or publish without human approval.
- Do not claim a signature proves the shield is correct; it proves origin and
  integrity `[docs]`.
- Do not treat `source_derived_unvalidated` as validated. The shipped
  `kernel-cve` manifest says the conditions were derived from source fixes and
  not validated against an exploit `[repo]`.
- Do not run a weaponised exploit against a production target. Use a disposable
  guest.
- Do not skip the workload test because the reproducer printed `BLOCKED`.
- Do not attach to a broad hook because it is easier; prefer the narrowest hook
  that covers the operation.

## 5. A bounded agent prompt

```text
You are authoring a Shirudo upatch, not signing or deploying it.

Inputs:
- CVE/advisory: <id and link>
- Target kernel: <release, arch, config>
- Attach kind: <lsm/fentry/fmod_ret/...>
- Must refuse: <operation>
- Must keep working: <operations + workload>
- Test target: disposable test VM only
- Key: a throwaway test key; never a production key

Do:
1. Read the kernel fix and the relevant upstream source.
2. Draft the BPF C and a README that states what it refuses, the error
   userspace sees, what must keep working, and what remains unprotected.
3. Build the .upatch and unload directive.
4. Test on the disposable test VM: before, loaded, unloaded.
5. Report exact commands and output.

Do not:
- sign for production, publish, or deploy;
- weaken the test to make it pass;
- claim correctness from the signature.
```

## 6. Lab vs production

| Area | This lab | Production authoring |
|---|---|---|
| Key | Throwaway test key | Protected operator key, human custody |
| Delivery | Local 9p; `e2e-registry` adds direct OCI tag; `e2e-registry-index` adds one-target signed index | OCI registry, fleet signed index/tree |
| Target | QEMU guest, CI kernel, `swtpm` | Hardware/VM, required kernel, TPM 2.0, measured UKI |
| Approval | Lab operator | Human review + signing + deployment decision |
| Validation | One CVE primitive | Exploit and workload tests on the shipping kernel |
| Scope | A proof of the mechanism | Fleet rollout, monitoring, incidents, upgrades |

## 7. References

- Upstream agent guidance: <https://github.com/shirudo-dev/shirudo/blob/main/AGENTS.md>
- Upatch authoring skill: <https://github.com/shirudo-dev/shirudo/blob/main/.agents/skills/upatch/SKILL.md>
- Upatch concepts: <https://docs.shirudo.dev/upatches/learn/concepts.html>
- Publish a package: <https://docs.shirudo.dev/upatches/publish/publishing.html>
- Who is Shirudo for: <https://docs.shirudo.dev/start/who-is-shirudo-for.html>
- Using Shirudo in a real deployment: [using-shirudo.md](using-shirudo.md)
- Components: [components.md](components.md)
