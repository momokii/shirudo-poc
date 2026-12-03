# Post-quantum signing key research — 2026-12-04

## Question

Is the registry-push signing key post-quantum? Does the builder use it
automatically? What setup is needed, and what happens if the operator already
has a non-post-quantum key?

## Primary sources read

Official:

- Cryptography: <https://docs.shirudo.dev/security/cryptography.html>
- Manage signing keys: <https://docs.shirudo.dev/operate/maintain/keys.html>
- genkey: <https://docs.shirudo.dev/reference/cli/genkey.html>
- build: <https://docs.shirudo.dev/reference/cli/build.html>
- Publishing: <https://docs.shirudo.dev/upatches/publish/publishing.html>
- PQC background: <https://docs.shirudo.dev/concepts/background/pqc.html>
- Threat model U4: `Documentation/security/threat-model.rst`

Pinned source:

- `util/sign.c`: `pkey_is_mldsa87()`, `cms_sign()`
- `util/preflight.c`: target certificate algorithm check
- `tools/shirudo-build/vouch.c`: vouch certificate check
- `tools/shirudo-build/bpm-publish.c`: index/tree signing path
- `tools/shirudo-build/shirudo-build.c`: key loading/checking

## Findings

1. **ML-DSA-87 is the signing algorithm.**
   `shirudo genkey` creates an ML-DSA-87 key and a self-signed certificate.
   The cryptography page says all five signed object types use ML-DSA-87
   (FIPS 204), and the signing code rejects any other private key.

2. **The builder is automatic.**
   There is no separate PQ flag. `shirudo build`, `bpm build`, `bpm push`, tree
   append and image signing use the key supplied via `--keys-dir`/`--key`.
   If the key is not ML-DSA-87, signing fails with an explicit error.

3. **Targets reject non-ML-DSA for BPF/config trust.**
   `util/preflight.c` checks the certificates `init` would enroll and refuses
   any algorithm other than ML-DSA-87. A classical key cannot be used as a
   production BPF/config signer.

4. **Repository certificate exception.**
   The keys page says repository index certificates are not required to be
   ML-DSA-87, and threat model U4 says index/tree verification accepts
   whatever algorithm the certificate holds (with no check for repository
   certificates). The cryptography page says indexes/trees use ML-DSA-87.
   These are inconsistent. Treat ML-DSA-87 as the safe choice; do not design
   around the exception. The `bpm push` signing path itself enforces ML-DSA-87.

5. **Replacing a live key is a trust rotation, not a file copy.**
   - BPF signer: generate standby, vouch with current key, add cert+vouch to
     config, stage config, reboot to enroll, switch signing, replace old
     upatches, then revoke old key through a signed config.
   - Config key: runtime with both config certificates, reboot, sign/activate
     new config, then runtime with only the new certificate, reboot.
   - Repository index: new cert in signed config, activate config, re-sign
     index, target repo update, then remove old cert.
   - `genkey --force` deletes the old private key; a target trusting the old
     certificate refuses the new artifacts, and the old certificate can no
     longer be used. Do not do this in place.

6. **No certificate expiration.**
   `genkey` writes a certificate with `notAfter 99991231235959Z`; retirement is
   by revocation, not expiry.

## Answer

- **Automatic?** Yes, when the key directory holds an ML-DSA-87 key produced by
  `shirudo genkey`. There is no extra post-quantum setup.
- **Non-PQ operator key?** Current signing commands fail; targets reject it for
  BPF/config. Re-key and rotate trust. For a repository-only certificate, the
  verification exception exists, but it is a residual risk and not a reason to
  keep a non-PQ certificate.
- **Can I just replace the key?** No. Generate a new key in a separate
  directory, vouch/enroll/stage/reboot (BPF) or dual-cert runtime (config),
  overlap, then revoke the old key. `--force` in place is a documented way to
  strand a target that trusts only the old certificate.

## Result

The user-facing setup/rotation page is
[`docs/post-quantum-keys.md`](../docs/post-quantum-keys.md).

## Verification

- Source and official pages read as above.
- No lab run was needed; this is a source/contract review.
