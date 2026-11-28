# Host baseline

Measured on 2026-11-25 on the development host. The lab does not modify this
host; all package installation happens inside the Docker image.

## Host

| Item | Value | Consequence |
|---|---|---|
| OS | Ubuntu 24.04.4 LTS | Docker host only |
| Kernel | `7.0.0-43-generic` | Not bpf-next; not a Shirudo target |
| Architecture | x86-64 | Supported by the lab |
| `/dev/kvm` | writable | QEMU/KVM acceleration works |
| Docker | 29.3.1 | Lab runtime |
| RAM | 22 GiB total, ~16 GiB available | One 4 GiB guest is comfortable |
| Disk | 177 GB free at baseline | Enough for image, cloud image, VM disks |

## Target requirements

| Requirement | Host status | Evidence |
|---|---|---|
| bpf-next kernel with signed-loader ABI and carried patches | ❌ | `uname -r` → `7.0.0-43-generic` |
| BTF | ✅ | `/sys/kernel/btf/vmlinux` (7,133,507 bytes) |
| `CONFIG_BPF_SYSCALL` | ✅ | `=y` |
| `CONFIG_BPF_JIT` | ✅ | `=y` |
| `CONFIG_BPF_LSM` and active `bpf` LSM | ✅ | `=y`; `/sys/kernel/security/lsm` contains `bpf` |
| `CONFIG_DEBUG_INFO_BTF` | ✅ | `=y` |
| `CONFIG_KEYS`, asymmetric keys, PKCS#7 | ✅ | `=y` |
| dm-verity and root-hash signature | ✅ | `CONFIG_DM_VERITY=m`, `DM_VERITY_VERIFY_ROOTHASH_SIG=y` |
| TPM 2.0 devices | ✅ | `/dev/tpm0`, `/dev/tpmrm0` present |
| Measured UKI production boot | ❌ | `/boot` has `vmlinuz`/`initrd`/GRUB, no UKI; `bootctl` absent |
| clang/LLVM 23 with BPF target | ❌ on host | not installed; provided by the image |
| OpenSSL 3.5 with ML-DSA | ❌ on host | host has 3.0.13; image builds 3.5.9 |
| tpm2-tss development, LuaJIT, libcurl development | ❌ on host | provided by the image |
| QEMU, swtpm, tpm2-tools, dracut, libguestfs | ❌ on host | provided by the image |
| `make`, `pkg-config`, Python 3, `dpkg-deb`, `curl`, `jq` | ✅ | present |
| Go 1.27 | ✅ | `go1.27.4` |
| `bpftool` | ✅ | `v7.7.0` |

## Memlock and kernel modules

The host has a finite memlock hard limit (`2,993,213,440` bytes); setting
`ulimit -l unlimited` as the user fails. The lab container runs with
`--ulimit memlock=-1`, so the binary sees unlimited. The Dockerfile also creates
a real `/lib/modules` directory because `supermin` expects one and the container
does not ship a kernel package.

## Conclusion

The host cannot be a Shirudo target as-is: the kernel is not bpf-next and the
boot chain is not a measured UKI. The supported lab path is:

```text
host -> Docker container -> QEMU/KVM guest (bpf-next) -> target
```

The host was left unchanged: no Shirudo, QEMU, clang, or swtpm packages were
installed. The only host-side state is Docker's image/volume, the `src/shirudo`
checkout, `results/`, and an optional user-level OpenSSL prefix from an earlier
experiment.
