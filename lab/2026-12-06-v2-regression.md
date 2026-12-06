# V2 regression — 2026-12-06

All proof commands were re-run after adding the signed-index E2E and the
layered documentation. Each exited 0.

| Proof | Date (UTC) | Result |
|---|---|---|
| `make e2e` | 2026-12-06T01:38:36Z | PASS; `before=SAFE`, `loaded=BLOCKED`, `unloaded=SAFE`, `tpm=ok` |
| `make e2e-registry-negative` | 2026-12-06T01:39:29Z | PASS; rogue/tampered/wrong-unload refused; `tpm=ok` |
| `make e2e-registry` | 2026-12-06T01:41:03Z | PASS; two targets; `tpm=ok` |
| `make e2e-registry-tls` | 2026-12-06T01:42:16Z | PASS; no-auth/wrong-CA refused; `tpm=ok` |
| `make e2e-multi VM_COUNT=2 KEEP_VMS=0` | 2026-12-06T01:43:56Z | PASS; two targets; `tpm=ok`; 0 VMs left |
| `make e2e-registry-index` | 2026-12-06T02:05:25Z | PASS; 1.0.0 -> 1.1.0; tampered index refused; `tpm=ok` |

The signed-index record is `lab/2026-12-06-signed-index-e2e.md`; the other
summaries are under `results/` (gitignored).

This record does not claim the broad case, the upatch tree, physical TPM,
Secure Boot, multi-arch, or hosted KVM CI.
