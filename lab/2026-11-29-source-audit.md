# Implementation source audit — 2026-11-29

## Scope

Audited the implementation and documentation added in this round against the
official documentation:

- `docs/concepts.md`
- `docs/multi-vm-poc.md`
- `docs/verification.md`
- `docs/use-cases-and-security-boundaries.md`
- `scripts/proof.sh`, `scripts/e2e.sh`, `scripts/e2e-multi.sh`
- the related upatch definitions in `docs/glossary.md`, `docs/shirudo-context.md`,
  `docs/components.md`, `docs/architecture.md`, `docs/using-shirudo.md`,
  `docs/end-to-end-process.md`, and `docs/explained-simply.md`

## Method

- Read the official pages for BPF, BPF LSM, fmod_ret, BPF signing, TPM, boot,
  dm-verity, OCI, signed-loader, Java agents, upatch format, scalability,
  attest, deployment checklist, and system requirements.
- Checked all external URLs used by the docs.
- Compared every `[docs]` claim with the page that owns it.
- Kept lab-only behaviour marked `[inference]` or `[repo]`.

## Findings

### Fixed: Java upatch was overgeneralised

Several documents said an upatch is a BPF program/signed loader. The official
pages are more precise:

- a **BPF upatch** carries a loader and payload; the kernel verifies the loader;
- a **Java agent upatch** carries a `.jar` and no loader; the target verifies it
  in userspace and the kernel never sees the payload.

The affected definitions in `docs/concepts.md`, `docs/glossary.md`,
`docs/shirudo-context.md`, `docs/components.md`, `docs/architecture.md`,
`docs/using-shirudo.md`, `docs/end-to-end-process.md`, and
`docs/explained-simply.md` were corrected.

Official sources:

- <https://docs.shirudo.dev/internals/signed-loader.html>
- <https://docs.shirudo.dev/upatches/write/java-agents.html>
- <https://docs.shirudo.dev/reference/formats/upatch-format.html>

### Documented, not hidden: the lab does not use the production delivery path

`make e2e-multi` copies the same `.upatch` over a 9p share. It does not run
`bpm push`, `bpm install`, an OCI pull, or a tree sync. The docs say this
explicitly, so the lab result is not presented as a registry/fleet result.

Official delivery and fleet rules:

- <https://docs.shirudo.dev/operate/plan/scalability.html>
- <https://docs.shirudo.dev/operate/run/deliver-packages.html>
- <https://docs.shirudo.dev/operate/deploy/deployment-checklist.html>

### Documented, not hidden: test-only weakening

The proof sets `crypto.af_alg_restrict=0` so the unprivileged reproducer can
reach the AF_ALG path. This is a demo setting. The docs mark it as test-only and
the security page keeps it outside the lab boundary.

### Fixed: resource pressure could leave a stale PASS

A three-VM run under memory pressure lost the canary VM and left an older
two-VM `multi-summary.txt` visible. The harness now clears the summary/evidence
before the preflight and requires about 4 GB per VM plus a 2 GB reserve. The
failure and fix are recorded in
[`2026-11-29-multi-vm-resource-failure.md`](2026-11-29-multi-vm-resource-failure.md).

### Fixed: small parser edge

`VM_COUNT=08` was accepted by the digit check but interpreted as octal by Bash
arithmetic. The script now parses the count in base 10.

## Verdict

The product claims marked `[docs]` are aligned with the official pages. The
multi-VM harness is a lab tool, not a Shirudo feature, and its direct-copy scope
is stated. The remaining gaps are the documented ones: at the time of this
audit, no OCI registry path; a later `make e2e-registry` adds a direct OCI tag
install, but not signed-index subscription. Also no
physical TPM, no production UKI/Secure Boot, no real canary traffic split, no
fleet scale, and no multi-architecture run.

## Verification

- 55 external URLs checked; all returned HTTP 200.
- `make e2e` and `make e2e-multi VM_COUNT=3 KEEP_VMS=0` passed after the fixes.
- `make lint` passed.
