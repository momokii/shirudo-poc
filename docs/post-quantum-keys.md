# Post-quantum signing keys: setup and rotation

Shirudo signs its artifacts with **ML-DSA-87** (FIPS 204), not RSA or ECDSA
`[docs]`. This page answers three practical questions:

1. does the builder use ML-DSA automatically?
2. what do I do if the operator already has a non-post-quantum key?
3. how do I replace a key without breaking a target?

The short answer:

> `shirudo genkey` creates ML-DSA-87 only. The builder uses the key you pass to
> it; there is no separate “enable post-quantum” flag. If the key is not
> ML-DSA-87, signing fails. Replacing a key is a **trust rotation**, not just a
> file copy.

## 1. What is signed with what?

| Object | Signed by | Algorithm |
|---|---|---|
| Upatch loader / unload directive | `shirudo build`, `shirudo bpm build` | ML-DSA-87 `[docs]` |
| Repository index | `shirudo bpm push` | ML-DSA-87 through the signing path `[repo]` |
| Tree publication | `shirudo bpm tree append` | ML-DSA-87 `[docs]` |
| Config root | image generators / operator config key | ML-DSA-87 `[docs]` |
| Vouch | `shirudo keys vouch` | ML-DSA-87 `[docs]` |
| BPF admission | kernel verifies loader against `.bpf` keyring | Only ML-DSA certificates enrolled by `init` `[repo]` |

`shirudo genkey` writes `signing_key.pem` and `cert.der` as ML-DSA-87; the
certificate is self-signed, `CN=shirudo`, and has no expiration date
`[docs]`.

The signing code refuses any other key:

```text
<key>: <type> key; shirudo signs with ML-DSA-87 only (re-key with shirudo genkey)
```

That check is in the operator signing path `[repo]`. The target preflight also
refuses a non-ML-DSA trusted set, so a classical key cannot silently drift into
the kernel keyring `[repo]`.

## 2. Does the builder use it automatically?

Yes—if the key directory contains the key that `genkey` made.

```bash
shirudo genkey --keys-dir "$KEYS"
shirudo build shield.bpf.c --keys-dir "$KEYS" -o shield.upatch
shirudo bpm build pkg --version 1.0.0 --keys-dir "$KEYS"
shirudo bpm push pkg-1.0.0.bee oci://registry/ns/pkg --keys-dir "$KEYS"
```

There is no `--pq` or `--post-quantum` flag. The builder reads the key and
uses ML-DSA-87.

Nuance for `bpm push`: it does **not** read `SHIRUDO_KEYS_DIR`; pass
`--keys-dir` explicitly, or pass `--index-key` and `--index-cert` `[docs]`.

## 3. “My operator already uses a non-PQ key.” What now?

It depends which key.

### 3.1 BPF / upatch / config signing key

A current target cannot enforce a non-ML-DSA key. If that key is in use, treat
the deployment as **not compliant with the current signing contract** and
rotate it.

Do **not** do this:

```bash
shirudo genkey --force --keys-dir "$KEYS"   # replaces the old pair
```

`--force` deletes the old private key. A target that trusts only the old
certificate will refuse everything the new key signs, and nothing can sign for
the old certificate again `[docs]`.

### 3.2 Repository index certificate only

There is a documented residual-risk exception: the target's repository-index
verification may accept a certificate whose algorithm is not ML-DSA-87, and the
keys page says repository certificates are not required to be ML-DSA-87
`[docs]`. This is a known limitation (threat model U4), not a recommendation.

The official cryptography page says indexes and trees should be ML-DSA-87,
while the keys page and threat model describe the non-ML-DSA verification
exception. Treat this as a source inconsistency; **use ML-DSA-87 for repository
certificates too**, and do not build a policy that depends on the exception.

`bpm push`'s signing path itself enforces ML-DSA-87 `[repo]`; a non-ML-DSA
certificate is a verification-side exception, not a supported operator
signing mode.

## 4. Rotating an ML-DSA-87 BPF signer

The safe pattern is **overlap, then revoke**.

### Step 1 — create a standby key in a different directory

```bash
shirudo genkey --keys-dir "$KEYS_STANDBY"
```

### Step 2 — vouch for it with the current key

```bash
shirudo keys vouch "$KEYS_STANDBY/cert.der" \
  -o standby.vouch --keys-dir "$KEYS_CURRENT"
```

### Step 3 — put the cert and vouch in the signed config

```text
config-root/keys/trusted/<standby-fingerprint>.der
config-root/keys/trusted/<standby-fingerprint>.vouch
```

The names must match; an unvouched certificate refuses the whole config
`[docs]`.

### Step 4 — stage and reboot

```bash
target# shirudo image stage <prefix>
target# shirudo image status
target# reboot
```

A live config activation can **revoke** a signer, but it cannot enroll a new
one. The new signer enters the `.bpf` keyring only when `init` enrolls the
staged config at boot `[docs]`.

### Step 5 — verify both signers

```bash
target# shirudo keys
```

Look for the standby certificate in the trusted set and the `.bpf` keyring.

### Step 6 — switch new publications to the standby key

For the first tree publication signed by it, name the previous certificate:

```bash
shirudo bpm tree append ... --keys-dir "$KEYS_STANDBY" \
  --previous-cert "$KEYS_CURRENT/cert.der"
```

### Step 7 — re-sign/replace old upatches before revoking

Revoking a BPF signer purges upatches it signed and unloads them `[docs]`.
Make sure replacements exist first.

### Step 8 — revoke the old signer via a signed config

Put the old cert under `config-root/keys/revoked/<fingerprint>.der`, build and
activate the config, then check `shirudo keys` and `status` `[docs]`.

## 5. Rotating the config signing key

Use an overlap so the selected config stays verifiable:

1. Create new config key D.
2. Build a runtime containing **both** config certificates C and D.
3. Deploy that runtime and reboot.
4. Sign a new config with D and activate it.
5. Build a runtime with only D’s certificate, deploy, reboot.

No target command enrolls or removes a config certificate live; it changes
with the authenticated runtime image and reboot `[docs]`.

## 6. Rotating a repository index certificate

1. Create the new ML-DSA certificate.
2. Put it in the signed config image’s `etc/shirudo/bpm/keys/` and update the
   repository definition if the name changed.
3. Activate the config.
4. Sign a new index with the new key (`bpm push --keys-dir` or
   `--index-key`/`--index-cert`).
5. Have the target run `bpm repo update`.
6. Remove the old certificate through a signed config.

The index signing key and the BPF/config signing keys are separate trust
decisions, even if one key is reused for several roles `[docs]`.

## 7. Checklist

- [ ] Key generated by `shirudo genkey`, not imported RSA/ECDSA.
- [ ] Key file mode `0600`; key directory owned and not group/other writable.
- [ ] `shirudo build` / `bpm build` / `bpm push` use explicit `--keys-dir`.
- [ ] Target `shirudo keys` shows only ML-DSA-87 certificates.
- [ ] New signer is vouched, staged, and enrolled at boot before switching.
- [ ] Old upatches are replaced before the old signer is revoked.
- [ ] Config-key rotation uses a runtime with both certificates, then a reboot.
- [ ] No `--force` in-place key replacement on a live trust set.
- [ ] Repository index certificate is also ML-DSA-87.

## 8. Sources

- [Cryptography](https://docs.shirudo.dev/security/cryptography.html)
- [Manage signing keys](https://docs.shirudo.dev/operate/maintain/keys.html)
- [genkey](https://docs.shirudo.dev/reference/cli/genkey.html)
- [build](https://docs.shirudo.dev/reference/cli/build.html)
- [Publish a package](https://docs.shirudo.dev/upatches/publish/publishing.html)
- [Post-quantum cryptography](https://docs.shirudo.dev/concepts/background/pqc.html)
- [Threat model](https://docs.shirudo.dev/security/threat-model.html)
- Upstream source at the pinned commit:
  - `util/sign.c` — `cms_sign` requires ML-DSA-87
  - `util/preflight.c` — target rejects non-ML-DSA certificates
  - `tools/shirudo-build/vouch.c` — vouch requires ML-DSA-87
  - `tools/shirudo-build/bpm-publish.c` — index/tree signing path
