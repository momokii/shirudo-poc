# Components

This page is a map of the pieces you meet in a Shirudo deployment. It is a
**component reference**, not a step-by-step installation guide. For the order to
deploy them, use the official
[deployment checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html).
For the lab's simplified topology, see [Architecture](architecture.md); for the
real deployment model, see [Using Shirudo in a real deployment](using-shirudo.md).

> New to the terms? Read [Shirudo explained simply](explained-simply.md) and the
> [glossary](glossary.md). For who owns each piece, see
> [How Shirudo works end to end](end-to-end-process.md).

## At a glance

| Component | Where it runs | What it does | What it is not |
|---|---|---|---|
| **Operator role** | A host you control | Holds the private key; builds, signs, publishes, verifies offline | A daemon, control plane, or fleet manager |
| **Target role** | The protected Linux machine | Verifies signatures, enforces at the kernel, measures state | An application sidecar or agent |
| **`shirudo` CLI** | Operator and target | One binary with role-specific commands | Two separate products |
| **`shirudo-build` helper** | Operator host only | Signing, clang compilation, image generation | Installed on the target |
| **Upatch** | Built on operator; loaded on target | Signed BPF loader + payload + maps + attach metadata | A kernel module or a full kernel update |
| **Package / Beefile** | Operator and registry | Versioned `.bee` package describing upatches | A running service |
| **OCI registry** | Infrastructure | Stores signed packages, indexes, and trees | A trusted control plane |
| **Runtime image** | Target, `/run/shirudo/runtime` | Read-only dm-verity image with the executable and bootstrap trust | The host root filesystem |
| **Config image** | Target, `/run/shirudo/config` | Signed dm-verity image with repositories, certificates, labels, tree subscription | A local config file |
| **UKI + initrd** | Target boot | Measured boot, runtime root hash, `shirudo init` before workloads | A normal distro initrd |
| **`.bpf` keyring** | Target kernel | Holds trusted certificates; sealed by `init` | A userspace key store |
| **Private bpffs** | Target, `/run/shirudo/bpffs` | Pins links and maps; protected by LSM hooks | Public debugfs |
| **TPM NV register + eventlog** | Target TPM + `/var/lib/shirudo` | Records every load/unload; signs evidence | Proof that a shield is correct |
| **systemd units/timers** | Target | One-shot pull, export, reconcile, status | A long-running daemon |
| **Optional collector/backend** | Infrastructure | Receives OTLP status and map snapshots; can check quotes | Required for enforcement |
| **Application/workload** | Target | Your actual software | Part of Shirudo |

## Operator side

### Operator host and key

The operator host holds the private signing key (`signing_key.pem`) and its
certificate (`cert.der`). `shirudo genkey` creates an ML-DSA-87 key in the keys
directory `[docs]`. The operator signs:

- upatches and unload directives;
- package indexes and tree publications;
- config image roots;
- vouchers for additional keys.

The private key never goes to a target. A target holds only public
certificates `[docs]`. The operator verifies TPM evidence offline with
`attest predict`, `verify`, and `challenge`; it never opens a TPM `[docs]`.

The operator is stateless: it writes the key pair and the files named on the
command line, and keeps no cache, inventory, or record of what it published
`[docs]`.

### `shirudo` and `shirudo-build`

One binary serves both roles `[docs]`. On the operator, commands such as
`build`, `bpm build`, `bpm push`, `bpm tree append`, `image build`, `image
verify`, and `keys vouch` are implemented by a separate helper,
`shirudo-build` `[docs]`. The helper links the signer, runs clang to compile
BPF, and runs `veritysetup` for images. The operator package installs it; the
target package does not, so the signing code and compiler are not reachable on
a target `[docs]`.

### Images and packages

| Artifact | Produced by | Purpose |
|---|---|---|
| `.upatch` | `shirudo build` | A signed container: BPF carries a loader plus payload; Java carries a jar |
| Unload directive | `shirudo build --unload` | Signed artifact that removes one payload |
| `.bee` package | `shirudo bpm build` | Versioned package with upatch, unload directive, README, certificate, build record |
| Signed index | `shirudo bpm push` | Registry index that targets verify |
| Signed tree | `shirudo bpm tree append` | Ordered add/delete operations with selectors |
| Runtime image | `shirudo image build`/generators | Read-only executable and bootstrap trust |
| Config image | image generators | Repositories, certificates, labels, tree subscription, export settings |
| UKI/initrd | `shirudo-gen-initrd` + platform tooling | Measured boot entry that starts Shirudo before workloads |

## Target side

### Target host

A target is a Linux machine with TPM 2.0, a bpf-next kernel with the
signed-loader ABI and carried patches, BPF LSM, the dm-verity keyring, and
systemd/dracut in the initrd `[docs]`. It never holds the private signing key.

The target package installs the static `shirudo` binary, `shirudo-gen-initrd`,
the `90shirudo` dracut module, the systemd services and timers, and a udev rule.
It carries no key and no configuration file `[docs]`.

### `shirudo init`

`shirudo init` runs twice per boot `[docs]`:

1. **From the initrd**: mounts the runtime and config images, enrolls the
   trusted certificates into the `.bpf` and `.dm-verity` keyrings, seals them,
   loads the embedded enforcement programs, restores archived upatches, and
   binds the per-boot TPM measurement register.
2. **From the root filesystem**: checks the work of the first run and adopts its
   record. You do not run it by hand.

### Boot and images

- **UKI** — a signed, measured unified kernel image. The initrd carries the
  runtime image's root hash, so the measured boot covers it `[docs]`.
- **Runtime image** — dm-verity image at `/run/shirudo/runtime`; holds the
  executable, the initial BPF certificate, the config-verification certificate,
  and bootstrap settings. Its root hash is in the initrd `[docs]`.
- **Config image** — dm-verity image at `/run/shirudo/config`; holds
  repositories, certificates, tree subscription, node labels, vouched/revoked
  certificates, and export settings. Its root hash is signed; it is mounted
  read-only and `noexec` `[docs]`.
- **initrd/dracut** — the `90shirudo` module copies the binary and the
  `shirudo-initrd.service` into the initrd `[docs]`.

### Enforcement state

| State | Location | Protected by |
|---|---|---|
| Trusted certificates | Kernel `.bpf` keyring | Sealed by `init` and `lsm/key_permission` |
| Links, maps, identity map, counters | Private bpffs `/run/shirudo/bpffs` | BPF LSM hooks on unlink, rename, mount, descriptor access |
| Archived upatches, eventlog, package/tree state, cached images | `/var/lib/shirudo` | Seal labels |
| Measurement register | TPM NV index `0x01818E00` | TPM write policy and `lsm/tpm_command` |

### TPM and attestation

The TPM has two jobs `[docs]`:

- it holds a per-boot NV extend register that records every change to the
  loaded upatch set, with an append-only eventlog;
- it signs a quote and a certification of that register so the operator can
  verify the state offline.

The operator pins the attestation key (AK), checks that it belongs to the same
TPM as the endorsement key (EK) with a credential challenge, and verifies the
quote against a fresh nonce and the expected register `[docs]`. This proves
provenance and state, not that the shield is correct `[docs]`.

### systemd units and timers

Every service is `Type=oneshot`; there is no daemon `[docs]`:

| Unit | Runs | Trigger |
|---|---|---|
| `shirudo-initrd.service` | `shirudo init` in the initrd | `initrd.target` |
| `shirudo.service` | `shirudo init` from the root filesystem | `sysinit.target` |
| `shirudo-keepalive.service` | `shirudo status --otel` | keepalive timer |
| `shirudo-map-export.service` | `shirudo upatch map --all` | map-export timer |
| `shirudo-bpm-repo-update.service` | `bpm repo update` + `bpm upgrade` | repo-update timer |
| `shirudo-bpm-tree-sync.service` | `bpm tree sync` | tree-sync timer |
| `shirudo-xdp-reconcile.service` | `shirudo upatch reconcile` | timer + udev rule |

The timers pull about once a minute; the map export runs about every five
seconds; the keepalive runs about every minute `[docs]`.

### Registry, index, and tree

- The **OCI registry** stores packages, indexes, and tree publications. It is
  untrusted for integrity: a registry can withhold or replay, but cannot forge a
  signature `[docs]`.
- The **signed index** lists package versions. A target verifies the index
  signature against the repository certificate in its signed config image
  `[docs]`.
- The **upatch tree** is a signed, ordered list of add/delete operations. Each
  operation can select on kernel release, build ID, architecture, kernel
  configuration, and node labels `[docs]`.
- Targets verify tree publications against the BPF signers in their config:
  the runtime image's primary certificate plus vouched certificates, minus
  revoked ones `[docs]`. An operation whose selectors do not match is skipped
  and stays skipped `[docs]`.

## What is not a component

These are common misconceptions, not shipped pieces `[docs]`:

- **No LLM or inference on the target.** The agentic work is on the operator
  side; see [Authoring with an agent](agent-authoring.md).
- **No attack-signature database.** Each upatch carries code, not a pattern.
- **No daemon or listening socket.** Every operation is a one-shot command.
- **No fleet manager or push transport.** Targets pull from a registry.
- **No per-application sidecar.** Shirudo is a target-level kernel and boot
  layer `[inference]`.
- **No replacement for kernel updates.** An upatch covers the gap until the real
  fix boots `[docs]`.

## Lab shortcuts

The `make e2e` lab uses a deliberately small subset:

| Production component | Lab shortcut |
|---|---|
| Operator host | The same container, with a throwaway test key |
| Registry/index/tree | Direct file copy into a 9p share; `make e2e-registry` adds a direct OCI tag install |
| Physical TPM | `swtpm` software TPM |
| Signed UKI + measured boot | Test initrd and QEMU boot |
| Target hardware | Disposable QEMU guest |
| Application | Upstream CVE reproducer |

The lab is enough to prove the signed-upatch path and TPM measurement. It is not
a production deployment. See [Lab vs production](using-shirudo.md#9-lab-vs-production)
and [Setup, usage patterns, and multiple targets](setup-and-scaling.md).
For environment-specific deployment choices, see
[Deployment environments and readiness](environments.md).
