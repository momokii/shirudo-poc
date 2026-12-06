# Shirudo PoC Lab

A reproducible, Docker-based lab for **Shirudo**, the pre-release eBPF
live-patching platform from OpenAI and Cisco. The lab boots a disposable
bpf-next target inside a QEMU guest, loads a signed `upatch`, demonstrates the
CVE-2026-31431 mitigation from an unprivileged account, and verifies the TPM
evidence from the operator side.

The project is a **test environment**. It is not a production deployment guide
and it must not be pointed at production systems.

## Purpose and non-goals

For a practical expectation boundary after running the lab, read
[What Shirudo can and cannot protect](docs/expectations.md).

**Purpose**

- Give engineers a reproducible way to see a signed upatch load, block a CVE
  path, unload, and produce TPM evidence.
- Show two delivery styles: a direct 9p lab copy and a local OCI registry pull.
- Document the trust boundaries, setup, limits, and operator/target roles so the
  result is understandable without a cybersecurity background.

**Non-goals**

- A production deployment, fleet manager, or control plane.
- A fork or replacement for upstream Shirudo.
- A compatibility promise, a certification, or a claim that a shield is
  correct because it is signed.
- A substitute for a fixed kernel, a real registry, a physical TPM, or a
  production boot chain.

> **First time here?** Start with the [guided tour for software engineers](docs/start-here.md).
> It assumes Linux and Docker familiarity, not security expertise. For concepts,
> read [Shirudo explained simply](docs/explained-simply.md); the
> [glossary](docs/glossary.md) defines every term.

## Who this is for

- Engineers who want to run a real signed-upatch proof without becoming
  security specialists.
- Security engineers who want a reproducible lab and evidence.
- Agent developers exploring the operator-side authoring and approval workflow.
- Anyone evaluating Shirudo before investing in a production deployment.

You do not need to know eBPF, LSM, TPM, or CVE mechanics to run the proof. You do
need basic Linux and Docker skills.

## What this repo gives you

| You get | Why it matters |
|---|---|
| **One-command proof** | `./shirudo-lab e2e` boots a fresh VM, signs an upatch, runs the attack path as `nobody`, checks `BLOCKED`, and verifies TPM evidence. |
| **OCI delivery proof** | `./shirudo-lab e2e-registry` builds a signed `.bee`, pushes it to a local OCI fixture, and installs it on two targets through the registry. |
| **Fail-closed proof** | `./shirudo-lab e2e-registry-negative` shows a rogue signer, a tampered package, and a wrong unload are refused, with no load and no state change. |
| **TLS/auth proof** | `./shirudo-lab e2e-registry-tls` pushes and pulls over HTTPS with Basic auth, then refuses no-credential and wrong-CA pulls. |
| **Signed-index delivery** | `./shirudo-lab e2e-registry-index` activates a signed config image, verifies a repository index, installs/upgrades by repository name, and refuses a tampered index. |
| **Plain-language guide** | [Explained simply](docs/explained-simply.md) teaches the concepts with analogies and a glossary. |
| **Reproducible environment** | Ubuntu 26.04 image, pinned upstream commit, pinned kernel artifact, no host package installs. |
| **Diagrams** | System topology, trust chain, upatch lifecycle, and agent workflow. |
| **Real troubleshooting** | Every documented error was hit while building the lab, with the exact fix. |
| **Evidence, not claims** | `results/` contains TPM evidence and the E2E verify log. |
| **One entry point** | `./shirudo-lab` exposes every workflow; the Makefile and scripts remain the implementation. |

## What the lab proves

| Proof | Expected result |
|---|---|
| A signed `upatch` loads into a running bpf-next kernel | `signed loader accepted`, `measured` |
| A signed package reaches a target through an OCI registry | `bpm install`, signed loader, `verdict: ok` |
| A rogue signer, tampered package, or wrong unload is refused | non-zero refusal, `upatch list` empty, shield still active |
| A target pulls over HTTPS with credentials | `signed loader accepted`, `verdict: ok` |
| No credentials or a wrong CA is refused | non-zero refusal, `upatch list` empty |
| A target follows a signed repository index | `source=shirudo`, `1.0.0` -> `1.1.0`, `verdict: ok` |
| A tampered index is refused | non-zero `bpm repo update`, installed version unchanged |
| The CVE-2026-31431 reproducer reaches the vulnerable path before the shield | `SAFE` or `BROKEN` |
| The same reproducer runs as the unprivileged `nobody` account after the shield | `BLOCKED` |
| The precise splice probe before the shield | `SPLICE_OK` |
| The precise splice probe after the shield | `SPLICE_BLOCKED` |
| The unload directive removes the shield and the path returns | `SAFE` / `SPLICE_OK` |
| The TPM evidence verifies offline | `verdict: ok` |

The reproducer is the upstream test program `[repo]`, not a weaponised exploit.
It exercises the vulnerable `AF_ALG`/`splice` path and reports whether the page
cache was corrupted. The precise probe shows that only the zero-copy splice is
refused while the ordinary `sendmsg` copy path keeps working `[repo]`.

## Architecture

```mermaid
flowchart TB
    Host["Host\nUbuntu 24.04, Docker, /dev/kvm"]
    subgraph Container["Docker container: shirudo-poc (Ubuntu 26.04)"]
        Operator["Operator toolchain\nclang 23, OpenSSL 3.5.9, libguestfs"]
        QEMU["QEMU/KVM + swtpm"]
        subgraph Guest["Guest VM: bpf-next 7.4-shirudo-ci-20261123"]
            Target["Shirudo target\nruntime + config images"]
            Kernel["Linux kernel + BPF LSM"]
            TPM["TPM 2.0 emulator\nswtpm"]
        end
    end
    Host --> Container
    Operator -->|"build + sign"| Upatch[".upatch"]
    Upatch -->|"local 9p share (default)"| Target
    Upatch -.->|"make e2e-registry: OCI"| Target
    Target --> Kernel
    Target --> TPM
    TPM -.->|"quote + certification"| Operator
```

The **guest VM is the target**, not the container. Docker is only the build and
QEMU host. The host gets no Shirudo, QEMU, clang, or swtpm packages installed.

The container requires `--privileged`, `--init`, `/dev/kvm`, and unlimited
memlock. `--privileged` is needed by `libguestfs`; it weakens the container
boundary against the host. The guest remains the target boundary. Do not mount
the Docker socket or sensitive host directories into the container.

## Requirements

- Linux x86-64 host with Docker and a writable `/dev/kvm`
- A user in the `docker` group (or equivalent Docker access)
- Network access for the upstream checkout, apt packages, the bpf-next kernel
  artifact, and the Ubuntu cloud image
- About 20 GB free disk; 8 GB free RAM for a single VM, 10 GB for two, and 14 GB
  for three (the harness checks `MemAvailable`; actual QEMU RSS is lower)

Tested on Ubuntu 24.04 with Docker 29.3.1, kernel `7.0.0-43-generic`.
The host baseline is documented in [`docs/host-baseline.md`](docs/host-baseline.md).

## Quick start

```bash
./shirudo-lab bootstrap   # clone the pinned upstream checkout
./shirudo-lab image       # build the Docker image (~10-20 minutes)
./shirudo-lab up          # start the lab container
./shirudo-lab e2e         # boot a fresh VM and run the default proof
```

Optional, after the first run:

```bash
./shirudo-lab cases                              # list selectable CVE/vuln cases
./shirudo-lab e2e --case cve-2026-31431-broad    # broad AF_ALG comparison case
./shirudo-lab e2e-multi --count 3 --no-keep       # three targets; clean after
./shirudo-lab e2e-registry                       # build -> push -> OCI install -> TPM
./shirudo-lab e2e-registry-negative               # rogue signer/tamper/wrong unload
./shirudo-lab e2e-registry-tls                    # HTTPS + Basic auth
./shirudo-lab e2e-registry-index                  # signed config/index/timer
./shirudo-lab mem-report                         # guest cap vs QEMU RSS
```

`./shirudo-lab` is the single entry point; it calls the same Makefile targets.
Use `./shirudo-lab help` or [CLI reference](docs/cli.md) for every option.

`make e2e` uses a dedicated VM named `poc-e2e`, so it never touches an
interactive VM. It exits non-zero if any assertion fails and writes evidence to
`results/`. `CASE` defaults to `cve-2026-31431`; see [Selectable cases](docs/cases.md).

> **CI:** GitHub Actions runs `make lint`. The E2E test needs `/dev/kvm` and a
> privileged Docker container, so it is not part of hosted CI. Run `make e2e`
> locally or on a self-hosted runner with KVM.

Expected output (key lines; keyring and register values vary):

```text
experiment: CVE-2026-31431 - ...
fix under test: precise signed BPF LSM upatch ...
================ VM: poc-e2e ================
PHASE 1/4 - BEFORE SHIELD: ...
before: SAFE - the path was reachable; ...
SPLICE_OK means the zero-copy splice is allowed
PHASE 2/4 - LOAD: ...
load: signed loader accepted
load: the load was measured into the TPM
PHASE 3/4 - AFTER LOAD: ...
BLOCKED means the AF_ALG path was refused
SPLICE_BLOCKED ...
PHASE 4/4 - UNLOAD: ...
unload: SAFE - matches the before state ...
TPM: verdict ok
RESULT: before=SAFE | loaded=BLOCKED (probe=SPLICE_BLOCKED) | unloaded=SAFE | tpm=ok
Shirudo PoC E2E: PASS
result: before=SAFE -> loaded=BLOCKED (probe=SPLICE_BLOCKED) -> unloaded=SAFE -> tpm=ok
```

## Interactive lab

```bash
make vm                  # boot the default VM (poc)
make shell               # open a shell in the running VM
make vm-list             # list VM names and whether QEMU is running
make vm-reset VM_NAME=poc
```

`make vm` refuses to reuse an existing stopped VM name. Use `make vm-reset` to
recreate it, or choose a new name. `make shell` needs the VM to be running:

```bash
make shell VM_NAME=poc
```

If a command says a VM is not running, check the actual running name:

```bash
make vm-list
```

Then use that name, for example `make shell VM_NAME=quickstart2`. This is the
exact issue behind the `VM 'quickstart' is not running` error: the framework
was asked for `quickstart`, while a different VM (`quickstart2`) was running.

Inside the guest, use the target binary as root:

```bash
shirudo-runtime upatch list
```

The interactive shell also provides the alias `shirudo` for `shirudo-runtime`.
Use `shirudo-runtime` explicitly in non-interactive commands.

## Reading paths

| If you are... | Start here |
|---|---|
| Not sure where to start | [Choose your path](docs/choose-your-path.md) — four-command core, then optional depth |
| New to Shirudo or security | [Explained simply](docs/explained-simply.md) → [Glossary](docs/glossary.md) → [Reading the E2E log](docs/reading-the-e2e-log.md) → [Verification](docs/verification.md) |
| Ready to run the lab | [Quick start](#quick-start) → [Operations](docs/operations.md) |
| Reviewing security | [Security](docs/security.md) → [Architecture](docs/architecture.md) → upstream threat model |
| Want the real deployment model | [Using Shirudo in a real deployment](docs/using-shirudo.md) → [Components](docs/components.md) → [official checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html) |
| Protecting multiple VMs/targets | [Setup, usage patterns, and multiple targets](docs/setup-and-scaling.md) → [Scalability](https://docs.shirudo.dev/operate/plan/scalability.html) |
| Choosing a real environment | [Deployment environments and readiness](docs/environments.md) → [System requirements](https://docs.shirudo.dev/operate/plan/system-requirements.html) |
| Understanding the whole process | [How Shirudo works end to end](docs/end-to-end-process.md) — ownership, rules, sources, diagrams |
| What Shirudo is for / where it stops | [Use cases and security boundaries](docs/use-cases-and-security-boundaries.md) |
| How BPF, LSM, TPM, and measured boot work | [Concepts](docs/concepts.md) |
| Testing several targets at once | [Multi-VM E2E lab](docs/multi-vm-poc.md) |
| Choosing another CVE/vuln case | [Selectable cases](docs/cases.md) |
| Why VMs use less RAM than `-m 4G` | [Memory policy](docs/memory-policy.md) |
| Building an agent | [Agent workflow](docs/agent-workflow.md) → [Authoring with an agent](docs/agent-authoring.md) → [Contributing](docs/contributing.md) |
| Debugging a run | [Troubleshooting](docs/troubleshooting.md) → [Operations](docs/operations.md) |

## Repository layout

| Path | Purpose |
|---|---|
| `docs/` | Plain-language guide, glossary, FAQ, architecture, Shirudo context, agent workflow, verification, operations, security, troubleshooting |
| `scripts/` | Idempotent entry points used by the Makefile |
| `docker/Dockerfile` | Ubuntu 26.04 image with the operator toolchain and QEMU/swtpm |
| `lab/` | Raw experiment records |
| `examples/` | Expected outputs and reference material |
| `src/shirudo/` | Pinned upstream checkout, created by `make bootstrap` (ignored by git) |
| `results/` | Generated logs and TPM evidence (ignored by git) |

## Repository design

The public interface is the Makefile. A user needs only `make bootstrap`,
`make image`, `make up`, `make vm`, `make shell`, `make e2e`, and `make clean`.
The scripts under `scripts/` implement those commands; the Dockerfile and VM
internals stay behind that seam. The E2E test crosses the same interface a user
does, so the test exercises the real path rather than a parallel harness.

The documentation is layered for the same reason: the
[plain-language guide](docs/explained-simply.md) gives the mental model, the
[architecture](docs/architecture.md) gives the technical topology, and the
[lab record](lab/2026-11-25-cve-2026-31431-proof.md) gives the raw evidence.
Start at the layer you need.

## Documentation

- [Start here](docs/start-here.md) — a guided path from zero to a passing E2E
- [Shirudo explained simply](docs/explained-simply.md) — concepts for general engineers, with analogies
- [Glossary](docs/glossary.md) — every term used in this repository
- [FAQ](docs/faq.md) — common questions and quick fixes
- [How Shirudo works end to end](docs/end-to-end-process.md) — ownership, open-source rules, sources, and the full process
- [Concepts](docs/concepts.md) — BPF/eBPF, the verifier, LSM/fmod_ret, TPM PCR/NV/attestation, and measured boot, with diagrams
- [Use cases and security boundaries](docs/use-cases-and-security-boundaries.md) — what it is for, when it is not a fit, and what can bypass it
- [Architecture](docs/architecture.md) — components, trust chain, lifecycle
- [Components](docs/components.md) — every component, where it runs, and what it does
- [Using Shirudo in a real deployment](docs/using-shirudo.md) — operator/target/app roles, control, and the production checklist
- [Setup, usage patterns, and multiple targets](docs/setup-and-scaling.md) — what to set up, multiple VMs, capacity, canary rollout
- [Multi-VM E2E lab](docs/multi-vm-poc.md) — boot several independent targets and verify each TPM separately
- [Selectable CVE/vuln cases](docs/cases.md) — full-E2E cases, detector/Java/sandbox catalog, and how to add one
- [Memory policy](docs/memory-policy.md) — guest cap vs QEMU RSS, and the 4 GB/VM + 2 GB preflight
- [Local OCI registry E2E](docs/registry-e2e.md) — build/push/install through a lab registry, and its limits
- [Registry negative tests](docs/registry-negative.md) — what must be refused, and what the refusals do not prove
- [Registry TLS and Basic auth](docs/registry-tls.md) — HTTPS/auth success and failure cases, and their limits
- [Signed index, explained](docs/signed-index.md) — package-manager analogy and why the index is signed
- [Signed-index delivery E2E](docs/registry-index.md) — config image, repo update, timer upgrade, tampered index
- [CLI reference](docs/cli.md) — one entry point for every lab workflow
- [Post-quantum signing keys](docs/post-quantum-keys.md) — ML-DSA-87 setup, rotation, and the repository-certificate caveat
- [What Shirudo can and cannot protect](docs/expectations.md) — best case, conditional use, and non-guarantees
- [Deployment environments and readiness](docs/environments.md) — bare metal, VM/cloud, Kubernetes, container, edge, and readiness checks
- [Authoring with an agent](docs/agent-authoring.md) — the agent authoring loop, commands, and human approval
- [Shirudo context](docs/shirudo-context.md) — what Shirudo is and what it is not
- [Agent workflow](docs/agent-workflow.md) — where AI agents fit and where humans stay in control
- [Verification](docs/verification.md) — the exact E2E contract and expected outputs
- [Reading the E2E log](docs/reading-the-e2e-log.md) — plain-language meaning of SAFE/BROKEN/BLOCKED and which VM each line belongs to
- [Operations](docs/operations.md) — container and VM lifecycle, common errors
- [Security](docs/security.md) — scope, test keys, privileged container, supply chain
- [Troubleshooting](docs/troubleshooting.md) — known issues and fixes
- [Host baseline](docs/host-baseline.md) — measured host capabilities and gaps
- [Contributing](docs/contributing.md) — how to extend the lab without weakening it
- [Contributing (root)](CONTRIBUTING.md) — short entry point for a pull request
- [Security policy](SECURITY.md) — reporting, scope, and safe research rules

## Scope and limitations

- The guest runs the CI bpf-next kernel and a software TPM, not a production
  UKI or a physical TPM.
- The reproducer proves that the vulnerable path is reachable before the shield
  and refused after it. It does not prove a full exploit chain, a workload-wide
  guarantee, or fleet behaviour.
- Shirudo establishes **provenance, not correctness** `[docs]`. A signed upatch
  is not proof that its mitigation is correct.
- Upstream is pre-release and requires a custom bpf-next kernel `[docs]`.

## Public repository notes

The public POC repository is <https://github.com/momokii/shirudo-poc>.

This repository is safe to clone publicly:

- no secrets, production keys, personal paths, or machine-specific files are
  tracked;
- `src/` (the upstream checkout) and `results/` (generated evidence) are
  ignored;
- GitHub Actions runs `make lint`; the E2E proof is local or self-hosted because
  it needs KVM and a privileged container.

A fresh-clone verification (no local `src/`, `results/`, container, image, or
VM) is recorded in
[`lab/2026-11-28-public-clone-verification.md`](lab/2026-11-28-public-clone-verification.md).

## Upstream and license

The lab does not vendor Shirudo. `make bootstrap` clones the pinned upstream
checkout from <https://github.com/shirudo-dev/shirudo> (BSD-2-Clause). The
scripts and documentation in this repository are BSD-2-Clause; see `LICENSE`.
See [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md) before
opening a pull request or reporting a security issue.
