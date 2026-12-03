# Operations

This page covers the container and VM lifecycle, VM naming, restart behaviour,
and cleanup.

## Command summary

`./shirudo-lab` is the one entry point; see [CLI reference](cli.md). The Makefile
targets remain the implementation interface.

| Command | Purpose |
|---|---|
| `make bootstrap` | Clone the pinned upstream checkout |
| `make image` | Build the Docker image; `FORCE=1` rebuilds |
| `make up` | Start or reuse the lab container |
| `make down` | Stop the container; volume and results stay |
| `make vm` | Boot the default VM (`poc`) |
| `make vm-reset` | Delete and recreate a VM |
| `make vm-list` | List VMs and whether QEMU is running |
| `make shell` | Open an interactive shell in a running VM |
| `make e2e` | Run the complete proof on a fresh `poc-e2e` VM; `CASE=<id>` selects a full case |
| `make e2e-multi` | Run the same proof on independent targets; `VM_COUNT`, `KEEP_VMS` |
| `make e2e-registry` | Build/push/install through the local OCI registry fixture |
| `make registry-up` / `registry-down` / `registry-status` | Manage the local registry fixture |
| `make cases` | List selectable CVE/vuln cases and status |
| `make case-info` | Show one case: `CASE=<id>` |
| `make mem-report` | Show host memory, guest cap, and QEMU RSS |
| `make lint` | Shell syntax and repository checks |
| `make clean` | Remove container, volume, image, results; needs `CONFIRM=1` |
| `make distclean` | Also remove `src/`; needs `CONFIRM=1` |

## Why `make vm-ssh VM_NAME=quickstart` can fail

The test-VM framework tracks each VM by name. If you ask for `quickstart` while
only `quickstart2` is running, the framework reports:

```text
[test-vm] error: VM 'quickstart' is not running; start it with 'make -C testing vm VM_NAME=quickstart'
```

That is a naming mismatch, not a Shirudo failure. List the actual state:

```bash
make vm-list
```

Use the running name:

```bash
make shell VM_NAME=quickstart2
```

or create the requested VM:

```bash
make vm VM_NAME=quickstart
```

The single-VM E2E uses its own name, `poc-e2e`. The multi-VM E2E uses
`poc-fleet-*` names and cleans those names before booting. If a clean fails, it
now reports the failure instead of hiding it; do not run two fleet runs
concurrently.

## Existing VM state

`make vm` refuses a name that already has state, even if QEMU is stopped:

```text
[test-vm] error: VM_NAME 'quickstart' already has state at ...
```

Choose one:

```bash
make vm-reset VM_NAME=quickstart   # destructive: new disk and TPM
make vm VM_NAME=quickstart-new     # keep the old state
```

## Restart after a host reboot

Starting the container does **not** start QEMU or swtpm. The containers are
infrastructure; the VM processes are children of the container and do not
survive a stop.

```bash
make up
make vm-list
make vm VM_NAME=poc          # if no state exists
make vm-reset VM_NAME=poc    # if state exists but the VM is stopped
```

If the old VM state is valuable, boot a new name instead of resetting.

## Entering the guest

```bash
make shell VM_NAME=poc
```

The interactive shell aliases `shirudo` to `shirudo-runtime`. Non-interactive
commands should use `shirudo-runtime` explicitly.

## Persistence and data

| Data | Location | Survives container stop? |
|---|---|---|
| Docker image | Docker local store | yes |
| Build volume | `shirudo-poc-build-2604` | yes |
| VM disk/TPM state | `/workspace/shirudo/build/test-vm/vms/<name>` in the volume | yes |
| Host evidence/logs | `results/` bind mount | yes |
| Upstream checkout | `src/shirudo` on the host | yes |
| Container process | Docker | no; restart with `make up` |

`make down` keeps the volume and results. `CONFIRM=1 make clean` removes the
container, volume, image, and results. `CONFIRM=1 make distclean` also removes
`src/`.

## Updating the lab

The upstream commit is pinned in `scripts/lib.sh` (`SHIRUDO_REF`). To move to a
new commit:

```bash
rm -rf src/shirudo
SHIRUDO_REF=<new-short-sha> make bootstrap
FORCE=1 make image
make down
make up
```

Review upstream changes before moving the pin. The Docker image copies the
checkout, so a checkout change requires an image rebuild.

## Logs

| Log | Location |
|---|---|
| Container command output | `docker logs shirudo-poc` |
| E2E summary/evidence | `results/` |
| VM boot log | `build/test-vm/vms/<name>/console.log` in the volume |
| QEMU log | `build/test-vm/vms/<name>/qemu.log` |
| swtpm log | `build/test-vm/vms/<name>/swtpm.log` |
| Guest log | `build/test-vm/vms/<name>/result/guest.log` |

Inside the container, prefix these paths with
`/workspace/shirudo/build/test-vm/vms/<name>/`.

## Resource use

The image is about 1.5 GB. The build volume holds the Ubuntu cloud image,
kernel, runtime images, target dependencies, and VM disks; expect several GB.
The VM requests 4 vCPU and 4 GB RAM. Run one VM at a time unless the host has
enough memory.
