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
date: 2026-12-06T01:36:27Z
vm_count: 1
delivery: signed-config-image -> signed-index
registry: 10.0.2.2:5055 (lab fixture, HTTP, no auth)
source: shirudo
config_root: 110ddae362a0b09de9cb411e40c85dfa8a9cf3662064c157f124d0deecadf92c
payload_1.0.0: 5c086e3c9e93b0d3f2686f28b1022583c0e451d76270070a31cb0a1f9fd0eab0
payload_1.1.0: 5c086e3c9e93b0d3f2686f28b1022583c0e451d76270070a31cb0a1f9fd0eab0
tampered_index_blob: /results/registry/shirudo/bpm-index/blobs/sha256:dd4fcf47509cc624eac7298099ca5933537c5ffa1e6e71e7e66318782e33d5ba
install: 1.0.0 from shirudo -> BLOCKED
upgrade: 1.1.0 through shirudo service -> BLOCKED
tampered-index: repo update refused; 1.1.0 still loaded
result: before=SAFE -> 1.0.0=BLOCKED -> 1.1.0=BLOCKED -> tampered-index=refused/still-blocked -> uninstalled=SAFE -> tpm=ok
```

Config activation:

```text
Config root hash:      110ddae362a0b09de9cb411e40c85dfa8a9cf3662064c157f124d0deecadf92c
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
load/unload 1.1.0. Both versions had the same payload digest in this build.

## Mistakes found and fixed

1. The first run passed `PACKAGE_NAME` and `KEYS` into the package build but not
   `PACKAGE_REPO`/`REGISTRY_PORT`; `bpm push` failed with `Invalid argument`.
   Fixed by passing all four.
2. The repository timer was running, but the proof initially only started the
   service. Added an explicit `systemctl is-active` assertion.
3. TPM verification initially accepted the config root with a “no operator
   approval” note. Added `--expect-config-root` and `--expect-config-pcr=14`.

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
