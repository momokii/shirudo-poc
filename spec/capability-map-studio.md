# Capability Map: Shirudo Operations Studio — V1

Status: proposed

## Objective

A local-first Studio that makes a signed kernel mitigation **testable,
inspectable, approvable, and exportable** before anyone publishes it.

The Studio is an operator-side workflow. It does **not** add a daemon to a
target and does not manage a fleet in V1.

## Assumptions to confirm

1. V1 is **local-first / self-hosted**, not multi-tenant SaaS.
2. One operator runs it on the same machine as the lab (Docker + KVM).
3. The execution engine is the existing `bash shirudo-lab` harness, invoked as
   a subprocess; the Studio does not reimplement QEMU or the proof.
4. V1 works with the existing case catalog and BPF cases, not arbitrary remote
   targets.
5. V1 uses lab test keys; production key custody/HSM is deferred.
6. The UI is a browser app with an interactive test view, but **no unrestricted
   host shell**.
7. Approval and signing are explicit steps; a passing run alone is not approval.

If any assumption is wrong, correct it before Phase 1.

## Modules

| Module id | Responsibility | Depends on |
|---|---|---|
| `studio-workspace` | Local project, pinned Shirudo checkout, case selection, run configuration | — |
| `studio-runner` | Start/stop an isolated lab run, queue work, stream phase/log events | `studio-workspace` |
| `studio-evidence` | Parse summary, logs, manifest, and TPM verification; show before/after/diff | `studio-runner` |
| `studio-approval` | Explicit review, sign/package step, immutable audit record | `studio-evidence` |
| `studio-ui` | Interactive screens for run, phases, evidence, diff, approval | all above |

## Build order

```text
studio-workspace
        ↓
studio-runner
        ↓
studio-evidence
        ↓
studio-approval
        ↓
studio-ui
```

`studio-ui` may be sliced vertically earlier for a thin path, but it consumes the
contracts of the modules above rather than inventing its own state.

## Interfaces at the boundary

- `studio-runner` exposes a **run manifest** and an append-only event stream:
  phase, log line, assertion, evidence path, exit status.
- `studio-evidence` consumes the manifest/event stream and exposes a normalized
  result: before, loaded, unloaded, TPM verdict, limits.
- `studio-approval` consumes the normalized result and produces a signed artifact
  plus an audit entry; it must not be skippable by the UI.
- `studio-ui` displays, never silently approves.

## V1 success criteria

- Select a case and start an isolated run.
- Watch the phases and logs without a host shell.
- See the same PASS/FAIL contract as `bash shirudo-lab`.
- Inspect TPM evidence and the exact limits.
- Approve and export a signed artifact only after explicit confirmation.
- Re-run from an immutable audit record.
- No target daemon, no open target port, no claim of production readiness.

## Explicitly not in this map

- Fleet inventory/control plane.
- Multi-tenant SaaS, RBAC, SSO.
- HSM/KMS production key custody.
- Registry/index publishing (next initiative).
- Java/sandbox demos.
- Physical TPM, UKI, Secure Boot, multi-arch, hosted KVM CI.

## Open decisions

1. Browser stack and backend language.
2. Local desktop packaging vs local web server.
3. Single-user only, or a team/RBAC model later.
4. Whether arbitrary BPF sources are allowed in V1 or only catalog cases.
5. How the app stores runs/evidence (filesystem, SQLite, object store).
6. Whether signing uses the existing test keys or a separate app key.
7. Exact UX for “a passing run is not an approval”.

## Readiness verdict

**Ready for Phase 0 review: yes.**
**Ready for Phase 1 spec: only after the seven assumptions/decisions above are
confirmed.**
