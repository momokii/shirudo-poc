# Docker image

The lab image is an Ubuntu 26.04 environment with the operator toolchain and a
QEMU/swtpm test-VM host. It is not the target; the QEMU guest is.

## Contents

- clang/LLVM 23 from the upstream `install-clang.sh`
- OpenSSL 3.5.9 with ML-DSA in `/opt/openssl-3.5`
- QEMU, swtpm, tpm2-tools, libguestfs, dracut, cryptsetup
- build tools and the static libraries needed by the target bundle
- the pinned upstream checkout at `/workspace/shirudo`

## Why these choices

| Choice | Reason |
|---|---|
| Ubuntu 26.04 | The initrd needs `systemd-pcrphase-initrd.service` (systemd 259); 24.04 does not provide it. |
| `--init` at run time | PID 1 must reap `swtpm`; otherwise it stays a zombie and the TPM builder fails. |
| `--privileged` | `libguestfs`/`virt-customize` needs more than `--cap-add SYS_ADMIN` for its appliance and loop devices. |
| real `/lib/modules` | `supermin` requires the directory; kernel modules come from the cached Ubuntu kernel via `SUPERMIN_MODULES`. |
| `libtpms-dev`, `libltdl-dev`, autotools | The in-place VM bundle (`BUILD_CONTAINER=0`) builds a TPM simulator and static `tpm2-tss`. |
| `--ulimit memlock=-1` | Shirudo calls `mlockall`; the binary must see unlimited memlock. |

## Build and run

Use the repository root:

```bash
make image
make up
```

`make image` copies `src/shirudo` (created by `make bootstrap`) into the image.
`FORCE=1 make image` rebuilds it. `make down` stops the container; the build
volume and `results/` remain.

## Do not

- Do not mount the Docker socket or sensitive host directories.
- Do not use production keys.
- Do not treat the privileged container as a security boundary.
- Do not run untrusted guest images.

See [Architecture](../docs/architecture.md), [Operations](../docs/operations.md),
and [Troubleshooting](../docs/troubleshooting.md).
