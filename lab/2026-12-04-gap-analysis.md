# Gap analysis — 2026-12-04

## Scope

What is still missing from the lab/PoC relative to the official deployment
checklist and the security/test claims. This is a gap list, not a promise to
implement everything. The implementation-feasibility review is in
`lab/2026-12-05-remaining-gap-feasibility.md`.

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
| Rogue signer, tampered package, wrong unload refused | `e2e-registry-negative` |
| No-load/TPM-clean after refusals | `e2e-registry-negative` |
| TLS + Basic auth success/refusal | `e2e-registry-tls` |
| Signed config + repository subscription | `e2e-registry-index` |
| Timer/upgrade from a newer index | `e2e-registry-index` |
| Tampered index refused | `e2e-registry-index` |
| Memory/VM cleanup | preflight, `--no-keep` |
| Purpose, expectations, limits | README, `docs/expectations.md`, `docs/use-cases...` |
| CLI entrypoint | `./shirudo-lab`, `make test-cli` |

## What is missing

### 1. Signed-index subscription and timer upgrade

Implemented in `e2e-registry-index`:

- a signed config image with a repository definition and certificate;
- `image update` and `bpm repo update`;
- install by repository name;
- `shirudo-bpm-repo-update.timer` being active and the service upgrading
  1.0.0 to 1.1.0;
- a corrupted index blob being refused while 1.1.0 stays loaded.

Still missing:

- upatch-tree subscription and `shirudo-bpm-tree-sync.timer`;
- a real timer interval wait (the proof starts the service directly);
- production certificate/key hierarchy;
- signed-index rollback/downgrade policy.

The largest delivery gap is now covered for one target and one repository.

### 2. Negative signature/admission tests

Implemented in `e2e-registry-negative`:

- an untrusted signer is refused and nothing is loaded;
- a tampered package blob is refused and nothing is loaded;
- an unload directive with the wrong payload digest is refused while the shield
  stays active;
- the good package still installs after the refusals (recovery);
- TPM evidence covers only the good load/unload.

Still missing:

- manifest/index rollback and version-downgrade cases;
- certificate-chain and expiry cases;
- a tampered package under a **trusted** signer with a separately valid
  signature over the mutated payload (the current test corrupts a pushed blob).

### 3. TLS/auth registry

Partially implemented in `e2e-registry-tls`:

- HTTPS via a lab TLS terminator;
- Basic auth on push and pull;
- no-credential refusal;
- wrong-CA refusal;
- successful pull after the refusals.

Still missing:

- bearer-token/OIDC auth and credential helpers;
- mTLS/client certificates;
- expired-certificate, hostname-mismatch, and protocol-downgrade cases;
- production CA rotation/revocation.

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
| Config image/repositories/tree/labels | Repository covered by `e2e-registry-index`; tree/labels not |
| Collector/export | Not covered |
| Runtime/UKI/initrd | Test images; no production UKI |
| Target package/drop-ins | Covered in test VM |
| First boot/status/attestation | Covered in test VM |
| Package timers/upgrade | Timer active + service upgrade in `e2e-registry-index`; full interval not waited |
| Alerts/tamper monitoring | Not covered |
| Backup/incident/upgrade procedure | Docs only |

## Priority

1. **Physical TPM/UKI/Secure Boot** — validates the boot/evidence assumptions.
2. **Collector/attestation operations** — makes fleet monitoring real.
3. **Upatch-tree subscription** — the remaining delivery path.
4. **Multi-arch + hosted KVM CI** — broadens and automates validation.

The P0 negative signature/tamper cases are now covered by
`e2e-registry-negative`.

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
