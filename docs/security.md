# Security

This is a local lab. Its purpose is to demonstrate a signed-upatch workflow on a
disposable target, not to provide a hardened production environment.

> This page covers the **lab's** security. For the product's use cases, threat
> boundaries, and honest limits, read
> [Use cases and security boundaries](use-cases-and-security-boundaries.md).

## Signing keys

Shirudo signs artifacts with ML-DSA-87. For setup, automatic builder behavior,
the repository-certificate caveat, and safe key rotation, see
[Post-quantum signing keys](post-quantum-keys.md).

For what a passing signature/evidence test does **not** prove, see
[What Shirudo can and cannot protect](expectations.md).

## Registry fixture boundary

`make e2e-registry` starts `testing/helper/test-oci-registry.py` inside the lab
container on port `5055`. The target reaches it through QEMU user networking at
`10.0.2.2:5055`. The fixture:

- serves OCI manifests/blobs over **HTTP**;
- has **no authentication**;
- stores files under `results/registry`;
- is reachable only from the container/target network, not published to the
  host.

Do not put sensitive artifacts in it, and do not treat it as a production
registry. The production path needs HTTPS/TLS, auth, storage/backup, and target
credentials.

## Scope and non-goals

- The target is the QEMU guest. Do not run the lab against staging or
  production.
- The signing key is a throwaway test key created inside the container. Never
  use a production key.
- The lab does not prove a full exploit chain or workload-wide protection.
- The lab is not a template for deploying Shirudo to production. Production
  targets require a measured UKI, a physical TPM, and the upstream deployment
  guidance `[docs]`.

## Trust boundaries

```mermaid
flowchart LR
    Host["Host\nDocker"] -->|"privileged container"| Container["Container\noperator + QEMU"]
    Container -->|"QEMU/KVM"| Guest["Guest VM\nuntrusted workload"]
    Guest -->|"TPM evidence"| Operator["Operator verification"]
```

- The **guest** is the target and the untrusted workload boundary.
- The **container** is privileged to run `libguestfs` and QEMU. It is not a
  hard security boundary against the host. Do not mount the Docker socket,
  cloud credentials, SSH keys, production data, or the host root filesystem.
- The **host** runs Docker only. It should not receive Shirudo, QEMU, clang, or
  swtpm packages for this lab.

## Privileged container

`--privileged` is required because `libguestfs`/`virt-customize` needs more than
`--cap-add SYS_ADMIN` for its appliance and loop devices. A privileged container
has broad access to the host kernel and devices.

Consequences:

- Run the lab only on a host you control.
- Do not run untrusted guests or untrusted QEMU images.
- Do not expose the container to a network you do not trust.
- Stop the container when you are not using it.
- Treat any artifact produced by the guest as untrusted until verified.

The `--init` flag is also required so PID 1 reaps `swtpm`; without it, `swtpm`
stays as a zombie and the TPM builder fails.

## Keys and secrets

- The test signing key is created in
  `/tmp/shirudo-test-vm-private-0/operator-keys/` inside the container. It is
  ephemeral and is not committed.
- The repository contains no private keys, tokens, or credentials.
- `results/` contains public TPM evidence and signed test artifacts. It is
  gitignored.
- Never paste a production key, cloud credential, or personal token into an
  issue, log, screenshot, or commit.

## Supply chain

- The upstream checkout is pinned by `SHIRUDO_REF` in `scripts/lib.sh`. Update
  the pin deliberately and rebuild the image.
- The kernel artifact is pinned by the upstream `kernel-artifact.sh` run ID and
  checked by SHA-256.
- The Docker image is built from `ubuntu:26.04` and installs tools from the
  distribution and `apt.llvm.org`. It is not a reproducible-build guarantee; for
  production, pin package versions and image digests in your own pipeline.
- `make image` copies `src/shirudo` into the image. Review upstream changes
  before rebuilding.

## Network

The lab downloads:

- the upstream checkout from GitHub;
- the bpf-next kernel artifact from a pinned GitHub release;
- the Ubuntu 26.04 cloud image;
- apt packages and the LLVM repository;
- (optionally) the lab OCI registry fixture used by `make e2e-registry`.
  It is HTTP, unauthenticated, and runs inside the lab container; its port is
  not published to the host. It is not a production registry.

It does not enable a target listener. Shirudo's target is agentless: no daemon,
no listening socket, and no push channel `[docs]`.

## Data handling

- TPM evidence (`results/e2e-ev.json`) contains public certificates, quotes, and
  measurements. It does not contain the private key.
- Logs may include host paths, kernel versions, and test credentials for the
  disposable VM. Do not publish logs from a host that contains sensitive data.
- The test VM's `nobody` account and `af_alg_restrict=0` setting are lab
  fixtures, not production recommendations.

## Reporting

If you find a security issue in the lab, do not open a public issue with a
working exploit against a real system. Report it to the repository owner with
the affected script, the impact, and a minimal reproduction that uses the
disposable guest only.

## References

- Shirudo security model: <https://docs.shirudo.dev/security/security-model.html>
- Shirudo threat model: <https://docs.shirudo.dev/security/threat-model.html>
- Docker security: <https://docs.docker.com/engine/security/>
