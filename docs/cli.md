# `shirudo-lab`: one entry point

`./shirudo-lab` is a thin wrapper around the existing Makefile and scripts. It
does not reimplement the lab; it makes the supported workflows discoverable and
passes the same variables to the same targets.

```bash
./shirudo-lab help
./shirudo-lab help e2e-multi
./shirudo-lab doctor
```

The Makefile remains the implementation interface. The wrapper exists so a
person does not need to remember every target and variable.

`make test-cli` smoke-tests the command mapping without Docker, KVM, or a VM.

The core path is four commands. Everything after it is optional; use
[Choose your path](choose-your-path.md) to pick an advanced proof by question
instead of by command count.

Every proof prints `LAB TOPOLOGY` at the start and `FINAL LAB STATE` at the
end. That is where to look for the actual VM count: the operator container and
registry fixture are not target VMs.

## Quick start

```bash
./shirudo-lab bootstrap
./shirudo-lab image
./shirudo-lab up
./shirudo-lab e2e
```

## Reading the help

`./shirudo-lab` starts with two blocks:

- **Start here** — the five-command first run (`doctor`, `bootstrap`, `image`,
  `up`, `e2e`);
- **What do you want to prove?** — one line per proof, grouped by question.

The full command map follows. For a single proof, use its detailed help:

```bash
./shirudo-lab help e2e
./shirudo-lab help e2e-registry-index
```

Detailed help answers four questions before showing options:

1. What does the proof do?
2. What does success look like?
3. What does it **not** prove?
4. Which docs page should I read?

## Reading a running proof

Before a proof starts, the CLI prints a short banner:

```text
== SIGNED-INDEX E2E: repository delivery and timer upgrade ==
What happens: ...
Expected:     ...
Not proved:   ...
Docs:         docs/signed-index.md, docs/registry-index.md
```

The proof then prints its own `LAB TOPOLOGY`, numbered steps, per-target
`RESULT` lines, and `FINAL LAB STATE`. The banner is orientation; the numbered
steps and the PASS/FAIL summary are the actual contract.

## Command map

| Command | Underlying target | Purpose |
|---|---|---|
| `bootstrap` | `make bootstrap` | Clone the pinned upstream checkout |
| `image [--force]` | `make image` | Build the Docker image |
| `up` / `down` | `make up` / `down` | Start/stop the lab container |
| `vm [--vm-name]` | `make vm` | Boot/start a test VM |
| `vm-reset [--vm-name]` | `make vm-reset` | Recreate a VM (destructive) |
| `vm-list` | `make vm-list` | List test VMs |
| `shell [--vm-name]` | `make shell` | Open a shell in a VM |
| `e2e` | `make e2e` | Single-VM proof |
| `e2e-multi` | `make e2e-multi` | Independent target VMs |
| `e2e-registry` | `make e2e-registry` | OCI package push/pull proof |
| `e2e-registry-negative` | `make e2e-registry-negative` | Rogue signer, tamper, wrong unload refusals |
| `e2e-registry-tls` | `make e2e-registry-tls` | HTTPS + Basic auth, no-auth and wrong-CA refusals |
| `e2e-registry-index` | `make e2e-registry-index` | Signed config -> signed index -> timer upgrade -> tampered index |
| `registry-up/down/status` | `make registry-*` | Local OCI fixture lifecycle |
| `cases` | `make cases` | List selectable cases |
| `case-info` | `make case-info` | Show one case |
| `mem-report` | `make mem-report` | Memory policy/measurement |
| `doctor` | local checks | Docker, KVM, tools, disk, memory, git |
| `version` | local check | Commit, branch, working tree |
| `lint` | `make lint` | Repository checks |
| `clean --confirm` | `make clean` | Destructive cleanup |
| `distclean --confirm` | `make distclean` | Also remove `src/` |

## Examples

### Single VM

```bash
./shirudo-lab e2e
./shirudo-lab e2e --case cve-2026-31431
./shirudo-lab e2e --case cve-2026-31431-broad
./shirudo-lab e2e --vm-name my-e2e
```

### Multiple VMs

```bash
./shirudo-lab e2e-multi
./shirudo-lab e2e-multi --count 3 --no-keep
./shirudo-lab e2e-multi --case cve-2026-31431 --keep
./shirudo-lab e2e-multi --names "canary prod-1" --no-keep
./shirudo-lab e2e-multi --per-vm 5 --reserve 2
```

### Registry

```bash
./shirudo-lab registry-up
./shirudo-lab e2e-registry --targets 2
./shirudo-lab e2e-registry-negative
./shirudo-lab e2e-registry-tls
./shirudo-lab e2e-registry-index
./shirudo-lab registry-status
./shirudo-lab registry-down
```

### Registry options

```bash
./shirudo-lab e2e-registry --targets 1
./shirudo-lab e2e-registry --targets 2 --port 5056
./shirudo-lab e2e-registry --keep-vm --keep-registry
./shirudo-lab e2e-registry-tls --vm-name my-tls --tls-port 5443
./shirudo-lab e2e-registry-index --vm-name my-index
./shirudo-lab e2e-registry-index --keep-vm --keep-registry
```

### Cases/memory

```bash
./shirudo-lab cases
./shirudo-lab case-info --case cve-2026-31431-broad
./shirudo-lab mem-report
./shirudo-lab mem-report --per-vm 5 --reserve 2
```

### Dry run

```bash
./shirudo-lab --dry-run e2e-multi --count 3
./shirudo-lab e2e --dry-run --case cve-2026-31431-broad
LAB_DRY_RUN=1 ./shirudo-lab e2e-registry
```

Dry run prints the exact `make` invocation and changes nothing.

### Safety

```bash
./shirudo-lab clean --confirm
./shirudo-lab distclean --confirm
```

`clean`/`distclean` refuse without `--confirm`.

### Diagnose

```bash
./shirudo-lab doctor
./shirudo-lab version
./shirudo-lab vm-list
```

`doctor` checks Docker daemon, `/dev/kvm`, required commands, disk, memory, and
git. It does not start or modify the lab.

## Design

- **One door, no duplicate logic.** The wrapper calls `make`; the Makefile and
  scripts remain the source of truth.
- **Explicit options.** `--case`, `--count`, `--names`, `--keep`, `--per-vm`,
  `--targets`, `--port`, and `--confirm` map directly to documented variables.
- **Dry run.** `--dry-run` prints the command and exits; useful before a
  destructive or long run.
- **Doctor before run.** `doctor` catches missing Docker/KVM/tools early.
- **No hidden state.** The wrapper does not write files; generated evidence
  stays in `results/`.

## What the wrapper does not do

- It does not implement a control plane, registry auth, or production TPM.
- It does not hide lab limitations: `e2e-registry` uses a direct OCI tag;
  `e2e-registry-index` is the separate signed-index proof; TLS/auth is separate.
- It does not replace `docs/registry-e2e.md`, `docs/verification.md`, or the
  official Shirudo docs.

## Adding a command

1. Add the Makefile target or script first.
2. Add a `case` arm in `shirudo-lab`.
3. Add the command to `usage`, `docs/cli.md`, and `README.md`.
4. Run `./shirudo-lab --dry-run <command>` and the real command.
5. Add it to `scripts/lint.sh` if it is a required entry point.
