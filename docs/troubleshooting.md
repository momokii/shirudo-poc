# Troubleshooting

Every entry below was hit while building this lab. The error strings are the
ones the framework prints.

## The VM name is wrong

**Symptom**

```text
[test-vm] error: VM 'quickstart' is not running; start it with 'make -C testing vm VM_NAME=quickstart'
[test-vm] result: FAIL
make: *** [Makefile:226: vm-ssh] Error 1
```

**Cause:** the framework was asked for `quickstart`, but a different VM (for
example `quickstart2`) is the one that is running.

**Fix**

```bash
make vm-list
make shell VM_NAME=<the-running-name>
```

The E2E test uses `poc-e2e`, so it never depends on an interactive VM name.

## A VM name already has state

**Symptom**

```text
[test-vm] error: VM_NAME 'quickstart' already has state at ...
```

**Cause:** `make vm` refuses to overwrite an existing disk and TPM state.

**Fix**

```bash
make vm-reset VM_NAME=quickstart      # destructive
# or
make vm VM_NAME=quickstart-new        # keep the old state
```

For `make e2e-multi`, the harness cleans its own `poc-fleet-*` names first. If
it still reports this, a concurrent run or a failed clean is holding the state;
the script now prints the clean failure and refuses to hide it. Stop the other
run, then use `vm-stop`/`vm-reset` on the named fleet VM.

## `make e2e-registry` cannot start the registry

**Symptom**

```text
[poc] error: local OCI registry did not become ready on port 5055
```

**Cause:** a previous fixture is still holding port 5055, or the fixture failed
to start.

**Fix**

```bash
make registry-status
make registry-down
make registry-up
```

The registry is the upstream test fixture over HTTP, not a production service.

## The target cannot pull from `10.0.2.2:5055`

**Cause:** QEMU user networking gateway changed, or the fixture is stopped.

**Fix**

```bash
make registry-up
```

Then check from the guest with the target's network:

```bash
BPM_OCI_SCHEME=http NO_PROXY=10.0.2.2   shirudo-runtime bpm install oci://10.0.2.2:5055/...
```

The lab uses `10.0.2.2`, the QEMU host gateway. Do not expect the registry port
to be published on the host.

## `bpm install` returns 404 from the registry

**Cause:** wrong repository/tag or the package was not pushed.

**Fix**

```bash
make e2e-registry
```

The script rebuilds the package, pushes `shirudo/<name>:1.0.0`, and verifies the
package and `shirudo/bpm-index:stable` are served before installing.

## `systemd-pcrphase-initrd.service` is missing

**Symptom**

```text
shirudo-gen-initrd: missing from .../initrd.img: systemd-pcrphase-initrd.service
shirudo-gen-initrd: ... is not a shirudo initrd; regenerate it
```

**Cause:** the image was built on Ubuntu 24.04 (systemd 255). The test initrd
requires systemd 259, which provides the service.

**Fix:** use the Ubuntu 26.04 base in `docker/Dockerfile` and rebuild:

```bash
FORCE=1 make image
make down
make up
```

## `swtpm` did not exit / vTPM key creation failed

**Symptom**

```text
tpm-builder: swtpm <pid> did not exit
[test-vm] error: could not create the keys of the vTPM; see .../swtpm.log
```

**Cause:** `swtpm` exits as a zombie because the container's PID 1 is
`sleep infinity` and does not reap children. The builder waits ten seconds,
sees the zombie, and fails.

**Fix:** the container must run with `--init`. The scripts do this. If you
created the container manually:

```bash
make down
make up
```

## `libguestfs` / `supermin` fails

**Symptom**

```text
virt-customize: error: libguestfs error: /usr/bin/supermin exited with error status 1
supermin: error: lstat: No such file or directory: /lib/modules
```

**Cause:** `supermin` expects a real `/lib/modules` directory; a base container
does not have one, and a symlink confuses its ext2 path handling.

**Fix:** the Dockerfile creates a real empty `/lib/modules`. Rebuild the image
if you removed it. The cached Ubuntu kernel modules are supplied through
`SUPERMIN_MODULES`.

## `libtpms-dev`, `libltdl-dev`, or autotools are missing

**Symptom**

```text
error: libtpms is required for testing/helper/tpmsim-cmd
configure.ac:34: error: possibly undefined macro: LT_LIB_DLLOAD
autoreconf: error: /usr/bin/autoconf failed with exit status: 1
./bootstrap: autoreconf: not found
```

**Cause:** the VM bundle builds a TPM simulator and a static `tpm2-tss`. The
upstream build container provides these packages; the in-place build
(`BUILD_CONTAINER=0`) needs them in the lab image.

**Fix:** the lab image installs `libtpms-dev`, `libltdl-dev`, `autoconf`,
`autoconf-archive`, `automake`, `libtool`, and `systemd`. Rebuild with
`FORCE=1 make image`.

## The guest cannot see `build/tutorial`

**Symptom**

```text
upatch load: read /workspace/shirudo/build/tutorial/...upatch: No such file or directory
```

**Cause:** the guest's `/workspace/shirudo` is an overlay of the source
checkout; generated build artifacts are not part of the lower layer.

**Fix:** copy the artifact into the VM's 9p share and load it from
`/mnt/shirudo-out/`. The E2E script does this automatically.

## `shirudo: command not found` in a non-interactive command

**Cause:** the interactive `make vm-ssh` shell aliases `shirudo` to
`shirudo-runtime`; a non-interactive SSH command does not load that alias.

**Fix:** use `shirudo-runtime` explicitly.

```bash
shirudo-runtime upatch list
```

## The reproducer prints `UNSUPPORTED`

**Cause:** the fresh VM boots with `crypto.af_alg_restrict=1`, so an
unprivileged user cannot open the AF_ALG interface. The upstream tests run as
root and call `unrestrict()` themselves.

**Fix:** for the unprivileged demo, set it in the disposable guest:

```bash
sysctl -w crypto.af_alg_restrict=0
```

The E2E script does this. It is a test-VM setting, not a Shirudo change.

## Attestation says `FAIL state: register equals the expected value`

**Cause:** the prediction omits events. Every load and unload extends the
register. A second load/unload cycle adds two records; predicting only one
cycle cannot match.

**Fix:** include every event since boot in `attest predict`. The E2E test boots a
fresh VM and performs exactly one cycle. For a manual rerun, repeat the
`--event=load:...` and `--event=unload:...` options for each cycle.

## The container is running but QEMU is not

**Cause:** starting the container starts only `sleep infinity`. QEMU and swtpm
are started by the test-VM target.

**Fix**

```bash
make up
make vm VM_NAME=poc          # if no state
make vm-reset VM_NAME=poc    # if the state exists
make vm-list
```

## `/dev/kvm` is not writable

**Symptom**

```text
[poc] error: /dev/kvm is not writable; KVM is required
```

**Fix:** enable virtualization, load KVM, and ensure your user can write the
device. On a host without KVM the lab cannot run; QEMU TCG is not a supported
path for this test.

## The container uses an old image

**Symptom:** `make up` warns that the container uses an older image.

**Fix**

```bash
make down
FORCE=1 make image
make up
```

The container uses the image captured at creation time; rebuilding the image
does not update a running container.

## `make e2e` fails after a previous run

`make e2e` resets only `poc-e2e`; it does not touch your interactive VM. If it
fails, inspect:

```bash
make vm-list
docker logs shirudo-poc
cat results/e2e-summary.txt
```

If the failure is a stale half-built VM, rerun `make vm-reset VM_NAME=poc-e2e`
and then `make e2e`.

## Ubuntu package download fails with a curl TLS error

**Symptom**

```text
curl: (56) OpenSSL SSL_read: OpenSSL/3.5.9: error:0A000126:SSL routines::
unexpected eof while reading, errno 0
[test-vm-bundle] error: could not download Ubuntu kernel modules package ...
```

**Cause:** a transient network/TLS interruption while downloading the Ubuntu
kernel or modules package for the libguestfs appliance. It is not a repository
failure; the first public-clone verification hit it and passed on retry.

**Fix:** rerun `make e2e` (or the VM target). The build cache is reused. If it
persists, check network, proxy, DNS, and the Ubuntu mirror, then retry.

## Disk or memory pressure

The image is ~1.5 GB, the cloud image ~821 MB, and a VM disk is sparse but
several GB. Two 4 GB guests plus builds can exceed a small host. Stop unused
VMs with `make vm-reset` (or `docker stop shirudo-poc`) and remove old volumes
with `CONFIRM=1 make clean` when you no longer need the evidence.
