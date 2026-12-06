# Remaining-gap feasibility — 2026-12-05

## Question

Which gaps from `lab/2026-12-04-gap-analysis.md` can actually be implemented in
this lab, and which need hardware, a different host, or an upstream change?

This is a feasibility note. It is not a claim that every “yes” is already an
automated E2E test.

## Method

- Read the upstream operational docs and test-harness source at the pinned
  checkout `4973f9b`.
- Checked the host's architecture, TPM, Secure Boot, KVM, and QEMU capabilities.
- Ran a disposable probe VM (`poc-index-probe`) to test the hardest candidate:
  a signed config image with a repository definition, `bpm repo update`,
  `bpm install` by repository name, and the repository timer/upgrade.
- Removed the probe VM and stopped the registry afterwards.

## Verdict matrix

| Gap | Implementable here? | Why |
|---|---|---|
| Signed-index subscription | **Yes — prototype validated** | Built a signed config image with a repository definition; target activated it and `bpm repo update` succeeded. |
| Timer + `bpm upgrade` | **Yes — prototype validated** | `shirudo-bpm-repo-update.timer` was active; starting the service upgraded 1.0.0 to 1.1.0. |
| Tampered index refused | **Yes, not yet automated** | Once the target reads a signed index, mutating the index blob gives a signature/digest failure. |
| Bearer/OIDC token | **Yes, proxy extension** | `BPM_OCI_BEARER_TOKEN` is a documented target setting; the lab proxy can challenge/validate it. |
| mTLS / client certificates | **No, not without upstream change** | The documented registry knobs cover CA, scheme, username/password, and bearer token; no client-certificate setting is documented. |
| Certificate expiry/hostname mismatch/CA rotation | **Yes** | The TLS proxy already generates throwaway CA/server certificates; those are certificate-variant tests. |
| Trusted-signer malicious package | **Yes** | Build a package with the trusted key over altered content; the point is that a valid signature authenticates a key, not intent. |
| Physical TPM 2.0 | **No — unsafe here** | The host has a TPM 2.0, but a target VM would need passthrough, which extends the host's PCRs and changes host TPM state. |
| Production UKI + Secure Boot | **Partial / no validation here** | A UKI can be built, but Secure Boot is disabled and there is no OVMF/secure-boot test path; enabling it needs firmware/keys/reboot. |
| Fleet collector/SIEM | **Partial** | The upstream local telemetry stack can be run, but a real fleet (multi-host retention/HA/alerting) is not a single-VM lab test. |
| Multi-arch (arm64) | **No on this host** | Upstream supports arm64 targets, but this host is x86-64 and the container has only x86-64 QEMU; no arm64 emulator/rootfs is present. |
| Hosted KVM CI | **No** | GitHub-hosted runners do not provide `/dev/kvm`; the E2E needs a self-hosted KVM runner. |

## Probe evidence: signed-index subscription

### What was built

A config image source tree containing:

```text
etc/shirudo/shirudo.conf
etc/shirudo/bpm/registries.d/shirudo.conf
etc/shirudo/bpm/keys/shirudo.der
keys/trusted/<boot-key>.der
keys/trusted/<boot-key>.vouch
```

The repository definition was:

```ini
endpoint = oci://10.0.2.2:5055
index_repository = shirudo/bpm-index
key_file = /etc/shirudo/bpm/keys/shirudo.der
```

It was signed with the fixture config key (`config-c`) using
`shirudo-gen-image --kind config`, then verified with
`shirudo image verify`. The four files were copied to the VM share and
activated with:

```text
target# shirudo-runtime image update /mnt/shirudo-out/config-indexed
```

Result:

```text
Config root hash:      cf76fd00e7414851674bc9963f3a86133f49a1f5039afd8fa526ab8799e82cb4
Next boot root hash:   none
PCR:                   14
Sequence:              2
Pending:               no
Consistent:            yes
```

The registered repository was visible:

```text
Registered sources:
  shirudo
```

### Pull and install

After pushing a package and its signed index to the local fixture:

```text
target# BPM_OCI_SCHEME=http shirudo-runtime bpm repo update shirudo
# no output; exit 0

target# BPM_OCI_SCHEME=http shirudo-runtime bpm install shirudo/cve-2026-31431-alg-splice-block
upatch load: signed loader accepted ...
upatch load: ... measured ...
# exit 0

target# shirudo-runtime bpm list
Installed packages:
  NAME                             VERSION       SOURCE
  cve-2026-31431-alg-splice-block  1.0.0         shirudo
```

This proves the target can read a repository definition from a signed config
image, verify the signed index, install by repository name, and record the
source as `shirudo`.

### Timer and upgrade

After pushing 1.1.0 and creating the host-side transport file:

```text
target# mkdir -p /etc/shirudo/bpm
target# printf 'BPM_OCI_SCHEME=http\nNO_PROXY=10.0.2.2\n' >/etc/shirudo/bpm/environment
target# systemctl start shirudo-bpm-repo-update.service
```

The service exited 0 and logged:

```text
upatch unload: cve-2026-31431-alg-splice-block measured ...
upatch unload: cve-2026-31431-alg-splice-block detached and unpinned
upatch load: signed loader accepted ...
upatch load: cve-2026-31431-alg-splice-block measured ...
```

`bpm list` then showed `1.1.0` from source `shirudo`.

The timer itself was already active:

```text
NEXT                        LEFT LAST                         PASSED UNIT
Sun 2026-12-06 01:04:46 UTC  16s Sun 2026-12-06 01:03:45 UTC 44s ago shirudo-bpm-repo-update.timer
```

Important detail: the timer service reads transport/credentials from
`/etc/shirudo/bpm/environment`, which is **host state**, not part of the signed
config image. The HTTP fixture needs `BPM_OCI_SCHEME=http`; without it the
service tried HTTPS against an HTTP port and did not upgrade. `[inference]`

## Probe evidence: host limits

### Physical TPM

```text
$ cat /sys/class/tpm/tpm0/tpm_version_major
2
$ ls -l /dev/tpm0 /dev/tpmrm0
crw-rw---- 1 tss root 10, 224 /dev/tpm0
crw-rw---- 1 tss tss 252, 65536 /dev/tpmrm0
$ id
uid=1000(kelanach) ... groups=... (no tss)
```

The host is a physical Lenovo (`systemd-detect-virt` = `none`) with TPM 2.0, but
the lab target is a QEMU guest with `swtpm`. Passing the host TPM into the guest
would let the guest extend host PCRs; that is not an acceptable lab default.
A real physical-TPM test needs a dedicated host or a TPM that can be dedicated
to the target. `[inference]`

### Secure Boot

```text
$ mokutil --sb-state
SecureBoot disabled
```

Building a UKI is not the same as validating a Secure Boot chain. Enabling
Secure Boot would require firmware key enrollment and a reboot, which this lab
must not do implicitly.

### Architecture

```text
$ uname -m
x86_64
$ ls /usr/bin/qemu-system-*
# no host QEMU binaries
container$ command -v qemu-system-aarch64
# no aarch64 QEMU
```

The repository's container has only x86-64 QEMU. Upstream supports arm64
targets on arm64 hosts, not by emulating a different architecture in this
container. `[repo]`

### Hosted CI

The existing E2E requires `/dev/kvm`. GitHub-hosted runners do not expose it;
the repo already has a self-hosted KVM requirement for full E2E. `[repo]`

## What “yes” would take

### Signed-index E2E — small/medium

Add a script that:

1. builds and pushes a package/index;
2. builds a signed config image with a repository definition and index cert;
3. activates it with `image update`, checks `image status`;
4. runs `bpm repo update`;
5. installs by repository name and proves block/uninstall/TPM;
6. pushes a second version and exercises the timer/`bpm upgrade`;
7. optionally corrupts the index and proves `repo update` refuses it.

The probe already validated steps 1–6 manually. The remaining work is
automation, assertions, cleanup, documentation, and an explicit boundary about
the host-side `environment` file.

### Bearer auth / certificate failures — small

Extend the existing TLS proxy:

- accept `BPM_OCI_BEARER_TOKEN` and challenge with `Bearer`;
- add cases for expired certificate, hostname mismatch, and CA rotation;
- keep Basic auth as a separate case.

### Trusted-signer malicious package — small

Build a package with the trusted key but altered payload or source, then show
that the target accepts the signature (because the key is trusted) while the
package content is not what the operator intended. This is a **policy and
supply-chain** demonstration, not a bypass of the signature check.

### Physical TPM / Secure Boot — separate environment

Use a dedicated machine or a TPM assigned to the target. Do not pass the host
TPM into a disposable guest. For Secure Boot, enroll test keys in firmware and
use a dedicated boot path.

### Multi-arch — separate host

Use an arm64 host (native) with the upstream aarch64 test VM. Installing an
emulator inside the x86-64 container is not a faithful multi-arch validation.

### Hosted KVM CI — separate runner

Use a self-hosted runner with `/dev/kvm`, or keep E2E local and let hosted CI
cover only lint/docs/CLI.

## Recommendation

Implement in this order:

1. **Signed-index subscription + timer + tampered index** — highest value, and
   already proven feasible by the probe.
2. **Bearer auth + certificate-failure variants** — builds directly on the
   existing TLS proxy.
3. **Trusted-signer malicious package** — cheap and clarifies what signatures
   do and do not promise.
4. **Physical TPM / UKI / Secure Boot / multi-arch / hosted KVM** — only with
   dedicated hardware or runners; do not fake them in the current lab.

## Sources

Upstream, pinned `4973f9b`:

- `Documentation/operate/run/deliver-packages.rst` — repository definitions,
  `bpm repo update`, `bpm upgrade`, timer behavior, config-image location.
- `Documentation/operate/deploy/boot-integration.rst` — config image build and
  `shirudo image update`.
- `Documentation/operate/plan/scalability.rst` — per-target timer request rate.
- `Documentation/operate/plan/system-requirements.rst` — TPM 2.0,
  `/dev/tpmrm0`, and arm64 support.
- `Documentation/operate/deploy/deployment-checklist.rst` — config image and
  collector placement.
- `Documentation/reference/environment.rst` — `BPM_OCI_BEARER_TOKEN`,
  `BPM_OCI_CA_FILE`, and related transport settings.
- `testing/vm/image-fixtures.sh` — config-image fixture construction and
  `config-c` signing key.
- `testing/vm/run.sh`, `testing/vm/guest.sh` — test VM transport/CA/repository
  staging.

Local evidence:

- commands and outputs above from `poc-index-probe`, the lab container, and the
  host;
- existing lab records `lab/2026-12-05-registry-negative.md` and
  `lab/2026-12-05-registry-tls.md`.
