# Registry negative E2E — 2026-12-05

## What was tested

`make e2e-registry-negative` on one fresh target (`poc-negative`) against the
local OCI fixture, pinned upstream `4973f9b`.

The test builds three artifacts:

- a trusted package signed with the lab key;
- a rogue package signed with a fresh ML-DSA-87 key the target does not trust;
- a copy of the trusted package pushed under a second tag, then a package blob
  is mutated in the registry storage.

It then installs the good package and tries an unload directive that is signed
but names the wrong payload digest.

## Result

```text
Shirudo PoC registry negative E2E: PASS
date: 2026-12-05T04:11:45Z
vm_count: 1
delivery: oci-direct-tag
registry: 10.0.2.2:5055 (lab fixture, HTTP, no auth)
package: cve-2026-31431-alg-splice-block:1.0.0
payload: 9cf46df7f63d2c3b41f276a1db27a216e5f4f8e8bad8c216f809664746cc3a27
untrusted-signer: refused, no upatch loaded
tampered-package: refused, no upatch loaded
wrong-unload: refused, shield still active
vm: poc-negative result: before=SAFE -> good_install=BLOCKED/SPLICE_BLOCKED -> wrong_unload=refused/still_blocked -> uninstalled=SAFE -> tpm=ok
```

Observed refusals:

```text
# untrusted signer
bpm install: Key was rejected by service

# tampered package
bpm install: Key was rejected by service

# wrong unload
upatch unload: signed loader accepted, keyring ..., 165 instructions
upatch unload: payload_mismatch, the upatch loaded under
'cve-2026-31431-alg-splice-block' is not what the directive expects; refused
upatch unload failed: ... category=payload_mismatch ... loaded payload does not
match directive
```

After both install refusals:

```json
{"schema":1,"upatches":[]}
```

After the wrong unload, the reproducer was still `BLOCKED` and the probe still
`SPLICE_BLOCKED`. After the correct uninstall, the before state returned and the
TPM verification was `verdict: ok`.

## Mistake found and fixed during the run

The first version of the test copied the wrong-unload artifact to `/results`,
but the guest's `/mnt/shirudo-out` is the VM result share at
`build/test-vm/vms/<vm>/result`, not the host `/results` mount. The unload
failed with "No such file or directory", which would have been a false pass.

Fix:

- copy the signed unload into the VM result share before the attempt;
- require the refusal text to match `payload|digest|mismatch|does not match`.

The rerun produced the `payload_mismatch` refusal above.

## What this does not prove

- signed-index subscription (`bpm repo update`, timers, tampered index);
- TLS/auth registry;
- physical TPM / production UKI / Secure Boot;
- a tampered package that still has a valid signature over the mutated payload;
- manifest rollback or version-downgrade refusal.

The tampered-package diagnostic is the same generic `bpm` key-rejection text as
the rogue signer. That is the observed behavior; it is not evidence that both
failures happen at the same internal check.

## Evidence

- `results/registry-negative-summary.txt`
- `results/registry-negative/rogue-install.txt`
- `results/registry-negative/tampered-install.txt`
- `results/registry-negative/wrong-unload.txt`
- `results/registry-negative/predict.txt`
- `results/registry-negative/verify.txt`
- `results/registry-negative/ev.json`

## Command

```bash
make e2e-registry-negative
# or
./shirudo-lab e2e-registry-negative
```
