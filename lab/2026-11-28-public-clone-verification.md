# 2026-11-28 — Public-clone verification

Status: **PASS** (after one transient network retry).

## Goal

Prove that the repository works for someone who clones it with no local state:
no `src/`, no `results/`, no prepared Docker container, image, volume, or VM.

## Setup

- Source repository: the local `poc/` checkout, committed at `2fc457d`.
- Clone: `mktemp -d` + `git clone <poc> <tmp>`.
- New names to avoid touching the interactive lab:
  - image `shirudo-poc:public-test`
  - container `shirudo-poc-public`
  - build volume `shirudo-poc-build-public`
  - VM `poc-e2e-public`

## Commands

```bash
git clone <poc-repository> "$TMP"
cd "$TMP"

make lint
make bootstrap

SHIRUDO_POC_IMAGE=shirudo-poc:public-test FORCE=1 make image

SHIRUDO_POC_IMAGE=shirudo-poc:public-test \
SHIRUDO_POC_CONTAINER=shirudo-poc-public \
SHIRUDO_POC_BUILD_VOLUME=shirudo-poc-build-public \
E2E_VM_NAME=poc-e2e-public \
make e2e
```

## Results

- Fresh clone: 41 tracked files; `src/` and `results/` absent.
- `make lint`: **PASS**.
- `make bootstrap`: cloned upstream and checked out the pinned commit
  `4973f9b`.
- `make image`: built `shirudo-poc:public-test` (1.41 GB).
- `make e2e`: **PASS**.
  - `SAFE` / `SPLICE_OK` before the shield.
  - Load accepted and measured.
  - `BLOCKED` / `SPLICE_BLOCKED` after the shield.
  - Unload measured; `SAFE` / `SPLICE_OK` restored.
  - TPM evidence verified: 3 eventlog records, `verdict: ok`.

Summary:

```text
Shirudo PoC E2E: PASS
date: 2026-11-28T12:23:01Z
vm: poc-e2e-public
upstream: 4973f9b
payload: 8be0eb0cfa575698c7c2fb85b0722130bc6c29e60d636d026f304de9734dd686
attestation: verdict ok
```

The evidence is copied to `results/public-clone-e2e-*.json|txt` (gitignored).

## Transient failure

The first E2E attempt stopped while downloading the Ubuntu kernel modules
package:

```text
curl: (56) OpenSSL SSL_read: OpenSSL/3.5.9: error:0A000126:SSL routines::
unexpected eof while reading, errno 0
[test-vm-bundle] error: could not download Ubuntu kernel modules package ...
```

A retry of `make e2e` succeeded without changing the repository. This is a
network/TLS interruption in the Ubuntu mirror path, not a repo defect. If it
persists, check network/proxy/DNS and retry; the build cache is reused.

## Conclusion

A clean clone can build the image, boot the target, run the signed-upatch proof
from an unprivileged account, and verify the TPM evidence. The test is
reproducible without the prepared local state.

## Cleanup

The public-test container, volume, image, and VM were removed after copying the
evidence. The interactive lab (`shirudo-poc`, `poc-e2e`, `quickstart2`) was not
touched.
