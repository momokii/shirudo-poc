# Security policy

## Scope

This repository is a **test lab** for Shirudo. It is not a production deployment
guide and must not be pointed at production systems. The target is a disposable
QEMU guest; the signing key is a throwaway test key.

The detailed security model for the lab is in [docs/security.md](docs/security.md).
The upstream Shirudo security model and threat model are authoritative for the
product itself:

- <https://docs.shirudo.dev/security/security-model.html>
- <https://docs.shirudo.dev/security/threat-model.html>

## Supported versions

Only the `main` branch is supported. The lab tracks a pinned upstream commit and a
pinned kernel artifact; see `scripts/lib.sh` and the upstream
`testing/vm/kernel-artifact.sh`.

## Reporting a vulnerability

Use **GitHub private vulnerability reporting / security advisories** for this
repository. Do not open a public issue with a working exploit.

Include:

- the affected file or script;
- the impact and the conditions required;
- a minimal reproduction that uses the disposable guest only;
- whether the issue is in the lab or in upstream Shirudo.

Do not include real credentials, production data, personal data, or a private
signing key. The lab has no production secrets.

For a vulnerability in Shirudo itself, follow the upstream project's security
process. This repository only wraps the upstream code.

## Safe research rules

- Use the lab's disposable guest, not a production machine.
- Never use a production signing key in this repository.
- Never mount the Docker socket, cloud credentials, SSH keys, or production data
  into the container.
- Remember that the container runs `--privileged` for `libguestfs`. The guest is
  the target boundary; the container is not a hard host boundary.
- A privileged container and untrusted guest images are a dangerous combination.
  Run only trusted images and stop the container when you are done.

## Out of scope

- A full exploit chain against a production kernel.
- Production UKI, physical TPM, or fleet deployment issues.
- Vulnerabilities that require modifying the host outside the lab.
- Reports that include real user data or credentials.

## Credit

If you report a lab issue, say whether you want to be credited. There is no bug
bounty for this repository.
