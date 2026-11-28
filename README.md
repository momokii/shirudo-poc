# Shirudo PoC Lab

A reproducible, Docker-based lab for **Shirudo**, the pre-release eBPF
live-patching platform from OpenAI and Cisco. The lab boots a disposable
bpf-next target inside a QEMU guest, loads a signed `upatch`, demonstrates the
CVE-2026-31431 mitigation from an unprivileged account, and verifies the TPM
evidence from the operator side.

The project is a **test environment**. It is not a production deployment guide
and it must not be pointed at production systems.

## What the lab proves

| Proof | Expected result |
|---|---|
| A signed `upatch` loads into a running bpf-next kernel | `signed loader accepted`, `measured` |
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
    Upatch -->|"local 9p share"| Target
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
- About 20 GB free disk and 8 GB free RAM for the image, volumes, and VM

Tested on Ubuntu 24.04 with Docker 29.3.1, kernel `7.0.0-43-generic`.
The host baseline is documented in [`docs/host-baseline.md`](docs/host-baseline.md).

## Quick start

```bash
make bootstrap   # clone the pinned upstream checkout
make image       # build the Docker image (~10-20 minutes)
make up          # start the lab container
make e2e         # boot a fresh VM and run the complete proof
```

`make e2e` uses a dedicated VM named `poc-e2e`, so it never touches an
interactive VM. It exits non-zero if any assertion fails and writes evidence to
`results/`.

Expected output (key lines; keyring and register values vary):

```text
SAFE
SPLICE_OK
upatch load: signed loader accepted ...
upatch load: ... measured ...
BLOCKED
SPLICE_BLOCKED
upatch unload: ... measured ...
SAFE
SPLICE_OK
OK    state: register equals the expected value
verdict: ok
Shirudo PoC E2E: PASS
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

## Repository layout

| Path | Purpose |
|---|---|
| `docs/` | Architecture, Shirudo context, agent workflow, verification, operations, security, troubleshooting |
| `scripts/` | Idempotent entry points used by the Makefile |
| `docker/Dockerfile` | Ubuntu 26.04 image with the operator toolchain and QEMU/swtpm |
| `lab/` | Raw experiment records |
| `examples/` | Expected outputs and reference material |
| `src/shirudo/` | Pinned upstream checkout, created by `make bootstrap` (ignored by git) |
| `results/` | Generated logs and TPM evidence (ignored by git) |

## Documentation

- [Architecture](docs/architecture.md) — components, trust chain, lifecycle
- [Shirudo context](docs/shirudo-context.md) — what Shirudo is and what it is not
- [Agent workflow](docs/agent-workflow.md) — where AI agents fit and where humans stay in control
- [Verification](docs/verification.md) — the exact E2E contract and expected outputs
- [Operations](docs/operations.md) — container and VM lifecycle, common errors
- [Security](docs/security.md) — scope, test keys, privileged container, supply chain
- [Troubleshooting](docs/troubleshooting.md) — known issues and fixes
- [Host baseline](docs/host-baseline.md) — measured host capabilities and gaps
- [Contributing](docs/contributing.md) — how to extend the lab without weakening it

## Scope and limitations

- The guest runs the CI bpf-next kernel and a software TPM, not a production
  UKI or a physical TPM.
- The reproducer proves that the vulnerable path is reachable before the shield
  and refused after it. It does not prove a full exploit chain, a workload-wide
  guarantee, or fleet behaviour.
- Shirudo establishes **provenance, not correctness** `[docs]`. A signed upatch
  is not proof that its mitigation is correct.
- Upstream is pre-release and requires a custom bpf-next kernel `[docs]`.

## Upstream and license

The lab does not vendor Shirudo. `make bootstrap` clones the pinned upstream
checkout from <https://github.com/shirudo-dev/shirudo> (BSD-2-Clause). The
scripts and documentation in this repository are BSD-2-Clause; see `LICENSE`.
