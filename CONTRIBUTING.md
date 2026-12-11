# Contributing

Thanks for taking a look. This repository is a reproducible test lab for
Shirudo, not a production project.

The detailed guide is [docs/contributing.md](docs/contributing.md). In short:

1. Read [Shirudo explained simply](docs/explained-simply.md) if you are new to
   the concepts.
2. Keep documentation in English and write for general engineers. Define jargon
   on first use and link the [glossary](docs/glossary.md).
3. Do not commit secrets, production keys, personal paths, or generated
   `results/` and `src/` files.
4. Run the checks before opening a pull request:

```bash
bash shirudo-lab lint
bash shirudo-lab e2e
```

`make lint` runs shell syntax checks, shellcheck, repository checks, and the
secret scan. `make e2e` boots a fresh VM and runs the full signed-upatch proof,
including TPM attestation. It requires a Linux host with Docker and `/dev/kvm`.

5. Keep changes focused and explain the why in the commit body.
6. The lab is BSD-2-Clause. Do not vendor third-party code without recording its
   license and source.

## Scope

Good contributions include:

- clearer documentation for general engineers;
- fixes to the scripts or Dockerfile that keep the E2E passing;
- new, source-backed proofs using disposable guests;
- diagrams and troubleshooting entries based on real runs.

Out of scope:

- production deployment instructions;
- weaponised exploits;
- weakening the E2E assertions or the lab's safety guardrails;
- adding secrets, personal data, or machine-specific paths.

## Security

For a security issue in the lab, read [SECURITY.md](SECURITY.md). Do not open a
public issue with a working exploit.
