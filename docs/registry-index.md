# Signed-index delivery E2E

This is the advanced delivery proof behind [Signed index, explained](signed-index.md).
It answers one question:

> Can a target learn about a new signed package from a repository, install it by
> repository name, upgrade it through the repository service, and refuse a
> tampered index?

The lab answer is **yes**, on one disposable target with a local HTTP fixture.
It is not a production registry or a production key hierarchy.

```bash
bash shirudo-lab e2e-registry-index
# or
make e2e-registry-index
```

## Topology

```text
operator container
  ├─ HTTP OCI fixture        127.0.0.1:5055
  └─ builds/signs package, index, config image

target VM (poc-index)
  ├─ signed config image: repository definition + repository cert
  ├─ bpm repo update: verifies signed index
  ├─ bpm install shirudo/<package>
  ├─ repository timer/service: upgrade
  └─ tampered index: refused
```

The registry is a fixture inside the same container, not a target VM. The
operator is not a VM. The target is the only VM in this proof.

## What happens

| Step | Action | Expected |
|---|---|---|
| 1 | Build/push package `1.0.0` and signed index | registry serves package + `shirudo/bpm-index:stable` |
| 2 | Build and activate a signed config image with `registries.d/shirudo.conf` and `keys/shirudo.der` | `image verify` root hash; `Pending: no`, `Consistent: yes`, source `shirudo` |
| 3 | Target baseline | before state is `SAFE`/`SPLICE_OK` |
| 4 | `bpm repo update shirudo` and `bpm install shirudo/<package>` | `1.0.0`, signed loader accepted, `BLOCKED` |
| 5 | Push `1.1.0`, start repository service | timer active; upgrade to `1.1.0`; still `BLOCKED` |
| 6 | Corrupt the index blobs, `bpm repo update` | non-zero; `1.1.0` stays installed and loaded |
| 7 | `bpm uninstall` | before state restored; TPM `verdict: ok` |

## What the log looks like

The proof uses the same section banners as the other E2Es:

```text
SIGNED-INDEX E2E: config image -> signed index -> install -> timer -> tamper
LAB TOPOLOGY
STEP 1/7: build and push package 1.0.0
STEP 2/7: build and activate the signed config image
STEP 3/7: target baseline
STEP 4/7: repo update and install by repository name
STEP 5/7: push 1.1.0 and upgrade through the repository service
STEP 6/7: tampered index is refused
STEP 7/7: uninstall, restore, TPM evidence
FINAL LAB STATE
```

The important assertions:

```text
config activation is not pending
config activation is consistent
repository source is registered
bpm repo update shirudo
bpm list shows 1.0.0
repository timer is active
repository service upgraded to 1.1.0
tampered index refused
tampered index did not change the installed version
tampered index did not unload the shield
TPM verdict: ok
```

The tampered-index refusal is generic:

```text
bpm repo update: Key was rejected by service
```

That is the observed client diagnostic. The test corrupts a blob under the
index repository after the index was signed; the target does not update, does
not unload, and the installed version stays `1.1.0`. Do not read the exact
string as proof that a particular internal check failed first. `[inference]`

## Why the config image is needed

Repository definitions and repository certificates are inputs to the signed
config image, not files a target accepts from its writable root. While a config
image is active, changing those inputs locally is refused. The proof therefore:

1. copies `config-a` as a base;
2. adds `etc/shirudo/bpm/registries.d/shirudo.conf`;
3. adds `etc/shirudo/bpm/keys/shirudo.der`;
4. signs the new config with the fixture config key;
5. activates it with `image update`.

The config key and repository certificate are **lab fixtures**, not production
keys. The script fails loudly if the fixture key is absent; it does not invent a
trust chain. `[repo]`

## The host-state transport file

The repository service and timer read transport/credentials from
`/etc/shirudo/bpm/environment` on the target. That is host state outside the
signed config image. The local fixture is HTTP, so the proof writes:

```text
BPM_OCI_SCHEME=http
NO_PROXY=10.0.2.2
```

Without this file, the timer tries HTTPS against the HTTP fixture and the
upgrade does not happen. TLS/auth has its own proof:
[Registry TLS and Basic auth](registry-tls.md). `[repo]`

## Evidence

| Path | Meaning |
|---|---|
| `results/registry-index-summary.txt` | PASS, config root, payloads, tampered blob |
| `results/registry-index/config-verify.txt` | config image root hash |
| `results/registry-index/image-status.txt` | `Pending`/`Consistent` state |
| `results/registry-index/repo-update.txt` | repository update output |
| `results/registry-index/install-1.0.0.txt` | first install |
| `results/registry-index/service-upgrade.txt` | timer/service and `1.1.0` |
| `results/registry-index/tampered-index-update.txt` | refused update |
| `results/registry-index/tampered-index-blob.txt` | corrupted index blob path |
| `results/registry-index/uninstall.txt` | uninstall |
| `results/registry-index/predict.txt` | expected TPM chain |
| `results/registry-index/verify.txt` | TPM verification, `verdict: ok` |
| `results/registry-index/ev.json` | target evidence |

`results/` is local and gitignored.

## Commands and options

```bash
bash shirudo-lab e2e-registry-index
bash shirudo-lab e2e-registry-index --vm-name my-index
bash shirudo-lab e2e-registry-index --port 5055
bash shirudo-lab e2e-registry-index --keep-vm --keep-registry
```

Make equivalents:

```bash
make e2e-registry-index
make e2e-registry-index INDEX_VM_NAME=poc-index REGISTRY_PORT=5055
```

Default: one VM (`poc-index`), HTTP fixture on `5055`, both cleaned at the end.

## What this does not prove

- **Production key hierarchy.** The config key and repository certificate are
  test fixtures.
- **TLS or registry authentication.** The fixture is HTTP with no auth; see
  [`registry-tls`](registry-tls.md).
- **A production timer schedule or update window.** The proof starts the
  service directly after asserting the timer is active; it does not wait a full
  interval.
- **Host-state cleanup as part of the compared state.** The target is disposed
  after the run. The test-only HTTP environment file and the
  `crypto.af_alg_restrict=0` sysctl are not compared before/after; only the
  reproducer/probe result and the loaded upatch state are.
- **Rollback policy.** It upgrades forward; downgrade/rollback is a separate
  case.
- **Tampered manifest vs tampered index blob.** One index blob is corrupted.
- **Fleet scale.** One target and one registry fixture.
- **Physical TPM/UKI/Secure Boot.** The target uses the lab vTPM and test boot
  path.
- **That a signed package is safe.** It proves signed delivery and admission,
  not application correctness.

## Sources

- Upstream [Deliver packages](https://docs.shirudo.dev/operate/run/deliver-packages.html) `[docs]`
- Upstream [OCI registries](https://docs.shirudo.dev/concepts/background/oci.html) `[docs]`
- Pinned source `Documentation/operate/run/deliver-packages.rst` `[repo]`
- Pinned source `Documentation/operate/deploy/boot-integration.rst` `[repo]`
- Lab record `lab/2026-12-06-signed-index-e2e.md` `[repo]`
