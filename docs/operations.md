# Operations

This page covers the container and VM lifecycle, VM naming, restart behaviour,
and cleanup.

## Command summary

`bash shirudo-lab` is the one entry point; see [CLI reference](cli.md). The Makefile
targets remain the implementation interface.

| Command | Purpose |
|---|---|
| `bash shirudo-lab bootstrap` | Clone the pinned upstream checkout |
| `bash shirudo-lab image [--force]` | Build the Docker image; `--force` rebuilds |
| `bash shirudo-lab up` / `down` | Start/stop the lab container; the volume and results stay |
| `bash shirudo-lab vm` | Boot the default VM (`poc`) |
| `bash shirudo-lab vm-reset` | Delete and recreate a VM |
| `bash shirudo-lab vm-list` | List VMs and whether QEMU is running |
| `bash shirudo-lab shell` | Open an interactive shell in a running VM |
| `bash shirudo-lab e2e [--case ID]` | Run the complete proof; `--case` selects a full case |
| `bash shirudo-lab e2e-multi [--count N] [--keep/--no-keep]` | Same proof on independent targets |
| `bash shirudo-lab e2e-registry` | Build/push/install through the local OCI fixture |
| `bash shirudo-lab registry-up` / `registry-down` / `registry-status` | Manage the local registry fixture |
| `bash shirudo-lab cases` | List selectable CVE/vuln cases and status |
| `bash shirudo-lab case-info --case <id>` | Show one case, including its full explanation |
| `bash shirudo-lab mem-report` | Show host memory, guest cap, and QEMU RSS |
| `bash shirudo-lab lint` | Shell syntax and repository checks |
| `bash shirudo-lab clean --confirm` | Remove container, volume, image, results |
| `bash shirudo-lab distclean --confirm` | Also remove `src/` |

## Why `make vm-ssh VM_NAME=quickstart` can fail

The test-VM framework tracks each VM by name. If you ask for `quickstart` while
only `quickstart2` is running, the framework reports:

```text
[test-vm] error: VM 'quickstart' is not running; start it with 'make -C testing vm VM_NAME=quickstart'
```

That is a naming mismatch, not a Shirudo failure. List the actual state:

```bash
bash shirudo-lab vm-list
```

Use the running name:

```bash
bash shirudo-lab shell --vm-name quickstart2
```

or create the requested VM:

```bash
bash shirudo-lab vm --vm-name quickstart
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
bash shirudo-lab vm-reset --vm-name quickstart   # destructive: new disk and TPM
bash shirudo-lab vm --vm-name quickstart-new     # keep the old state
```

## Restart after a host reboot

Starting the container does **not** start QEMU or swtpm. The containers are
infrastructure; the VM processes are children of the container and do not
survive a stop.

```bash
bash shirudo-lab up
bash shirudo-lab vm-list
bash shirudo-lab vm --vm-name poc          # if no state exists
bash shirudo-lab vm-reset --vm-name poc    # if state exists but the VM is stopped
```

If the old VM state is valuable, boot a new name instead of resetting.

## Entering the guest

```bash
bash shirudo-lab shell --vm-name poc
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
| Container process | Docker | no; restart with `bash shirudo-lab up` |

`bash shirudo-lab down` keeps the volume and results.
`bash shirudo-lab clean --confirm` removes the
container, volume, image, and results. `CONFIRM=1 make distclean` also removes
`src/`.

## Updating the lab

The upstream commit is pinned in `scripts/lib.sh` (`SHIRUDO_REF`). To move to a
new commit:

```bash
rm -rf src/shirudo
SHIRUDO_REF=<new-short-sha> make bootstrap
FORCE=1 make image
bash shirudo-lab down
bash shirudo-lab up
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
