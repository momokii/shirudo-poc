# Gap analysis — 2026-12-04

## Scope

What is still missing from the lab/PoC relative to the official deployment
checklist and the security/test claims. This is a gap list, not a promise to
implement everything.

Primary references:

- [Deployment checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html)
- [Security model](https://docs.shirudo.dev/security/security-model.html)
- [Hardening checklist](https://docs.shirudo.dev/operate/plan/hardening.html)
- [Scalability](https://docs.shirudo.dev/operate/plan/scalability.html)
- [Interoperability](https://docs.shirudo.dev/operate/plan/interoperability.html)
- Local: `scripts/e2e.sh`, `scripts/e2e-multi.sh`, `scripts/e2e-registry.sh`,
  `docs/registry-e2e.md`, `docs/verification.md`, `docs/expectations.md`

## What is covered

| Area | Covered by |
|---|---|
| Signed upatch load/block/unload | `e2e`, `e2e-multi` |
| TPM measurement + offline evidence | every E2E |
| Independent targets | `e2e-multi` |
| OCI package build/push/pull | `e2e-registry` (direct tag) |
| Multi-target registry command | `e2e-registry --targets N` |
| Registry/index served | `e2e-registry` |
| Memory/VM cleanup | preflight, `--no-keep` |
| Purpose, expectations, limits | README, `docs/expectations.md`, `docs/use-cases...` |
| CLI entrypoint | `./shirudo-lab`, `make test-cli` |

## What is missing

### 1. Signed-index subscription and timer upgrade

`e2e-registry` pushes a signed index, but the target installs by **direct OCI
tag**. It does not exercise:

- `bpm repo update` against a repository configured in a signed config image;
- `bpm upgrade` from a newer index;
- `shirudo-bpm-repo-update.timer` and `shirudo-bpm-tree-sync.timer`;
- an index signature failure.

This is the largest delivery gap. It needs a signed config image containing
the repository definition and repository certificate.

### 2. Negative signature/admission tests

The current tests are happy-path. Missing:

- a package signed by an untrusted key must be refused;
- a tampered package/blob must be refused;
- a tampered index must be refused;
- an unload directive with the wrong payload digest must be refused;
- after every refusal, the good package must still install (recovery).

Without these, a verifier that accepts everything would still pass the
positive test.

### 3. TLS/auth registry

The registry fixture is HTTP with no authentication. Missing:

- HTTPS/TLS;
- registry auth/bearer token;
- target pull credentials;
- TLS failure behavior.

### 4. Production boot/TPM

The lab uses a test kernel, `swtpm`, test initrd, and no Secure Boot. Missing:

- physical TPM 2.0;
- production UKI + Secure Boot + PCR policy;
- physical/virtual target hardware matrix;
- TPM credential activation / EK CA validation.

### 5. Fleet/operations

Missing from the lab:

- fleet inventory and image/SBOM scanning;
- collector/SIEM integration and alerting;
- scheduled attestation and evidence retention;
- backup/recovery of `/var/lib/shirudo`;
- upgrade/canary procedure with the previous UKI kept;
- incident/tamper response drill;
- registry HA/rate-limit behavior at fleet scale.

### 6. Multi-architecture and hosted E2E

- x86-64 only; no arm64/riscv64 boot.
- Hosted CI runs lint + CLI smoke tests, not KVM E2E. E2E is local/self-hosted.

## Official checklist mapping

The 26-item deployment checklist is **not** fully exercised. The lab covers
the mechanism, not a production deployment:

| Checklist area | Lab status |
|---|---|
| Hardware/kernel/TPM/systemd/dracut | Test VM + `swtpm`; partial |
| Kernel config/cmdline/hardening | Test kernel; partial |
| Operator host | Covered |
| Key creation/custody | Test key; no custody/HSM |
| Config image/repositories/tree/labels | Fixture; no repo subscription |
| Collector/export | Not covered |
| Runtime/UKI/initrd | Test images; no production UKI |
| Target package/drop-ins | Covered in test VM |
| First boot/status/attestation | Covered in test VM |
| Package timers/upgrade | Not covered |
| Alerts/tamper monitoring | Not covered |
| Backup/incident/upgrade procedure | Docs only |

## Priority

1. **Negative signature/tamper tests** — proves fail-closed, not just success.
2. **Signed-index subscription + timer upgrade** — closes the largest delivery gap.
3. **TLS/auth registry** — moves the registry path toward production.
4. **Physical TPM/UKI/Secure Boot** — validates the boot/evidence assumptions.
5. **Collector/attestation operations** — makes fleet monitoring real.
6. **Multi-arch + hosted KVM CI** — broadens and automates validation.

## What is not missing

For the current lab scope, these are already present:

- purpose/non-goals;
- expectation boundary;
- best-case/conditional/non-guarantee page;
- ML-DSA-87 setup/rotation documentation;
- local OCI direct-tag proof;
- multi-VM enforcement proof;
- CLI entrypoint and smoke tests;
- source citations and link/URL checks.

The remaining items are validation breadth and production operations, not
missing explanations of the current PoC.
