# Upatch prototypes

This directory is for prototypes that extend the lab. One folder per experiment.

Rules:

- Do not store private keys, production certificates, or tokens here.
- Do not sign or deploy with a production key.
- Each prototype has a `README.md` that states:
  - the CVE or observation it addresses;
  - the hook and attach point;
  - the operations it refuses;
  - the operations that must keep working;
  - the test command and observed output.
- Prefer building from the pinned upstream source under
  `../src/shirudo/upatches/` until you need to modify something. Keeping the
  original source makes the result comparable.
- Record build output and payload digests in `../lab/`, not in this directory.

The first proof uses the upstream CVE-2026-31431 source and does not add a local
upatch. See [Verification](../docs/verification.md) for the exact sequence.
