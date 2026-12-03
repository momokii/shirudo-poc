# Glossary

Short definitions for the terms used in this repository. For the longer
explanations of BPF, LSM, TPM, and measured boot, see [concepts.md](concepts.md).
The
[official Shirudo documentation](https://docs.shirudo.dev/) is authoritative for
Shirudo concepts; terms marked `[repo]` come from the upstream source.

## Shirudo and security

**admission control** — The rule that decides whether code may load. In Shirudo,
only BPF loaded through a signed loader whose certificate is in the sealed
keyring is admitted `[docs]`.

**attestation** — The operator's offline check of a TPM quote and measurement.
It proves the target's TPM signed a particular state and that the eventlog
replays to it; it does not prove the mitigation is correct `[docs]`.

**CVE** — A public identifier for a known vulnerability. This lab uses
CVE-2026-31431.

**eventlog** — An append-only per-boot log that explains each TPM register
extension `[docs]`.

**exploit** — Code that takes advantage of a vulnerability. This lab uses a
**reproducer** or **probe**, not a weaponised exploit.

**measurement register** — A TPM NV extend index (default handle `0x01818E00`)
that records every change to the loaded upatch set. It is extend-only and clears
at TPM reset `[docs]`.

**mitigation / shield** — A program that refuses or narrows a dangerous
operation while the real fix is rolled out. In this lab, the shield is the
CVE-2026-31431 upatch.

**nonce** — A fresh random value in an attestation request. It prevents an
attacker from replaying an old quote.

**operator** — The host with the private signing key. It builds, signs, and
publishes; it verifies TPM evidence offline and keeps no target inventory
`[docs]`.

**provenance** — Where something came from and whether it was changed.
Shirudo's signature and measurements establish provenance, not correctness
`[docs]`.

**quote** — A TPM-signed statement about PCRs and the measurement register.

**signed loader** — A small `BPF_PROG_TYPE_SYSCALL` program that performs the
load inside the kernel. Signing the loader covers the instructions and payload
data the kernel actually verifies `[docs]`.

**target** — A Linux machine with TPM 2.0 that runs the Shirudo binary from an
authenticated image, enforces signatures, and measures its BPF state `[docs]`.

**TPM 2.0** — A discrete or firmware/software security chip that can hold
measurements and sign quotes. The lab uses the software emulator `swtpm`.

**OCI registry** — A service implementing the OCI Distribution API. It stores
repositories, blobs, manifests, and tags. It is distribution/storage, not a
control plane or a signer. The lab's registry fixture is HTTP-only.

**upatch** — A signed container. A BPF upatch carries a loader, payload
programs, maps, attach metadata, and optional decoders; a Java agent upatch
carries a jar and no loader `[docs]`. The name is short for
"micropatch"/"µpatch".

**upatch tree** — A signed, ordered set of operations with selectors that decide
which targets apply them `[docs]`. This lab does not use a tree for the first
proof.

## Kernel and eBPF

**AF_ALG** — The Linux kernel's cryptographic socket family. CVE-2026-31431 is
in the `algif_aead` path used by AF_ALG.

**BPF / eBPF** — A mechanism for running small programs inside the Linux
kernel at defined hook points. BPF programs are verified before they run.

**BPF LSM** — BPF programs attached to Linux Security Module hooks. They can
allow or refuse operations such as a socket send `[docs]`.

**CO-RE / BTF** — Compile Once, Run Everywhere. BTF describes kernel types; a
CO-RE program resolves struct offsets at load time against the target kernel.

**hook** — A point in the kernel where a BPF program can run. An LSM hook is the
usual choice for refusing an operation.

**LSM** — Linux Security Module. A framework of security hooks in the kernel.
Shirudo attaches BPF LSM programs to enforce its admission rules `[docs]`.

**syscall** — A system call: the interface between userspace and the kernel.

**verifier** — The in-kernel BPF verifier. It checks memory safety before a
program runs. Shirudo's signature check is additional; the verifier still runs
`[docs]`.

## Boot and platform

**dm-verity** — A Linux device-mapper target that verifies blocks against a
Merkle tree root hash. Shirudo uses it for read-only runtime and config images
`[docs]`.

**KVM** — Linux's kernel-based virtual machine acceleration. QEMU uses it to run
the guest at near-native speed.

**QEMU** — The emulator/virtual machine monitor that runs the guest kernel.

**swtpm** — A software TPM 2.0 emulator. It lets the lab test TPM behaviour
without a physical chip.

**UKI** — Unified Kernel Image: a single signed EFI binary containing the
kernel, initrd, and command line. Production Shirudo targets boot from a
measured UKI `[docs]`. The lab uses a simpler test boot.

## Lab and output

**`crypto.af_alg_restrict`** — A kernel sysctl. When `1`, unprivileged users
cannot open the AF_ALG aead interface. The E2E test sets it to `0` inside the
disposable guest so the `nobody` reproducer can reach the path.

**E2E** — End-to-end. `make e2e` boots a fresh VM and runs the whole proof.

**`make`** — The small public interface of this repository. The scripts behind
it hide the Docker and VM plumbing.

**`nobody`** — An unprivileged account. Running the reproducer as `nobody` shows
that the attack path is reachable without root.

**`SAFE`** — The reproducer reached the vulnerable path and the page cache was
not corrupted. It does not mean the vulnerable primitive is absent; see
`SPLICE_OK`.

**`BROKEN`** — The reproducer reached the path and detected page-cache
corruption. The upstream test accepts `SAFE` or `BROKEN` as "path reachable".

**`BLOCKED`** — The shield refused the AF_ALG/splice path.

**`SPLICE_OK`** — The precise probe was allowed to issue the zero-copy splice.

**`SPLICE_BLOCKED`** — The precise probe was refused, while the ordinary copying
`sendmsg` path still worked.

**`COPY_BLOCKED`** — Even the ordinary copying `sendmsg` was refused; that is too
broad for the precise case.

**`UNSUPPORTED`** — The probe could not create an AF_ALG interface. This can be
the test-VM sysctl or the expected result of the broad
`cve-2026-31431-broad` case; it is not a silent failure.

## Documentation markers

**`[docs]`** — A claim from the official Shirudo documentation.

**`[docs:openai]`** — A claim from the OpenAI announcement or figure.

**`[repo]`** — A claim from the upstream repository, scripts, or fixtures.

**`[inference]`** — A conclusion or analogy by the author, not a source statement.
