# Signed-index delivery E2E — 2026-12-06

## What was tested

`make e2e-registry-index` on one fresh target (`poc-index`) with the local OCI
fixture, pinned upstream `4973f9b`.

The proof built and signed:

- package 1.0.0 and its repository index;
- a config image with a repository definition and the repository certificate;
- package 1.1.0 for the timer/service upgrade.

## Result

```text
Shirudo PoC signed-index E2E: PASS
date: 2026-12-06T02:05:25Z
vm_count: 1
delivery: signed-config-image -> signed-index
registry: 10.0.2.2:5055 (lab fixture, HTTP, no auth)
source: shirudo
config_root: c87c410923885158516fd7cf5892be1254ca45c1b978391327a393f32f55f990
payload_1.0.0: 5c086e3c9e93b0d3f2686f28b1022583c0e451d76270070a31cb0a1f9fd0eab0
payload_1.1.0: 09890994ffd260b4e6d157ae99790ae83f2751fe866dd42cff6c3ff59f8f7848
tampered_index_blob: /results/registry/shirudo/bpm-index/blobs/sha256:33560ea5e5578719bd6990ea777d7a0d818d6ca89933e4b040bd024757ce39ce /results/registry/shirudo/bpm-index/blobs/sha256:60c8fb51e579855313497a131f32b221f6989a5c8032daecee464bdb708225b2
install: 1.0.0 from shirudo -> BLOCKED
upgrade: 1.1.0 through shirudo service -> BLOCKED
tampered-index: repo update refused; 1.1.0 still loaded
result: before=SAFE -> 1.0.0=BLOCKED -> 1.1.0=BLOCKED -> tampered-index=refused/still-blocked -> uninstalled=SAFE -> tpm=ok
```

Config activation:

```text
Config root hash:      c87c410923885158516fd7cf5892be1254ca45c1b978391327a393f32f55f990
PCR:                   14
Sequence:              2
Pending:               no
Consistent:            yes
```

Repository state after upgrade:

```text
Installed packages:
  NAME                             VERSION       SOURCE
  cve-2026-31431-alg-splice-block  1.1.0         shirudo
```

Tampered index refusal:

```text
bpm repo update: Key was rejected by service
```

The target kept `1.1.0`, kept the shield loaded, and the reproducer stayed
`BLOCKED`.

TPM verification included:

```text
OK    config: config root history matches the quoted PCR
OK    state: register equals the expected value
verdict: ok
```

The expected chain covered four runtime events: load/unload 1.0.0 and
load/unload 1.1.0. The payloads differ:

```text
1.0.0  5c086e3c9e93...
1.1.0  09890994ffd2...
```

The 1.1.0 source adds a harmless `size < 0` guard, so this is a real new
loader, not a metadata-only version bump. The script fails if the two payload
digests are equal.

## Mistakes found and fixed

1. The first run passed `PACKAGE_NAME` and `KEYS` into the package build but not
   `PACKAGE_REPO`/`REGISTRY_PORT`; `bpm push` failed with `Invalid argument`.
   Fixed by passing all four.
2. The repository timer was running, but the proof initially only started the
   service. Added an explicit `systemctl is-active` assertion.
3. TPM verification initially accepted the config root with a “no operator
   approval” note. Added `--expect-config-root` and `--expect-config-pcr=14`.
4. The first 1.1.0 build was byte-identical to 1.0.0. Added a harmless
   `size < 0` guard to the 1.1.0 source and an assertion that the payload
   digests differ.
5. The first tampered-index run corrupted the largest blob, which was an old
   manifest's signature, not the layer the `stable` manifest referenced. The
   target correctly ignored the stale blob and updated. The test now reads
   `manifests/stable`, parses its layers, and corrupts every layer the current
   index references.

The reruns produced the PASS above.

## What this does not prove

- TLS or registry authentication; see `lab/2026-12-05-registry-tls.md`.
- Production config/repository key hierarchy.
- Upatch-tree subscription or `shirudo-bpm-tree-sync.timer`.
- A real timer-interval wait; the proof starts the service directly.
- Rollback/downgrade policy, fleet scale, physical TPM, UKI, or Secure Boot.
- That a signed package is safe; it proves signed delivery and admission.

## Evidence

- `results/registry-index-summary.txt`
- `results/registry-index/config-verify.txt`
- `results/registry-index/image-status.txt`
- `results/registry-index/repo-update.txt`
- `results/registry-index/install-1.0.0.txt`
- `results/registry-index/service-upgrade.txt`
- `results/registry-index/tampered-index-update.txt`
- `results/registry-index/tampered-index-blob.txt`
- `results/registry-index/uninstall.txt`
- `results/registry-index/predict.txt`
- `results/registry-index/verify.txt`
- `results/registry-index/ev.json`

## Command

```bash
make e2e-registry-index
# or
./shirudo-lab e2e-registry-index
```
