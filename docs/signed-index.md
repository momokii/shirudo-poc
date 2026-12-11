# Signed index, explained

This page is for someone who has run the core `e2e` proof and wants to know how
a target receives a **new** shield without a human copying a file.

The short version:

> A signed config image tells the target which repository to trust. The target
> downloads that repository's signed index, verifies it, and then installs or
> upgrades packages listed in it.

If you know `apt`, npm, or a container registry, you already know the shape.

```mermaid
sequenceDiagram
    autonumber
    participant O as Operator
    participant R as OCI registry
    participant T as Target
    O->>R: push package and signed index
    O->>O: sign config image with repository definition
    O->>T: image update (signed config)
    T->>R: bpm repo update
    R-->>T: signed index
    T->>T: verify and cache
    T->>R: fetch package
    T->>T: signed load and TPM measure
    Note over T: timer/service runs repo update and upgrade
```

## The package-manager analogy

| Familiar idea | Shirudo equivalent |
|---|---|
| `/etc/apt/sources.list` | repository definition in the signed config image |
| repository signing key | repository certificate in the config image |
| `apt update` | `bpm repo update` |
| `apt install` | `bpm install <source>/<package>` |
| `apt upgrade` | `bpm upgrade` |
| unattended-upgrades timer | `shirudo-bpm-repo-update.timer` |

The analogy is not perfect, but it gives the right mental model: the target
pulls, verifies, and decides; the operator does not push into the target.

## The three signatures

A useful simplification:

1. **Config image signature** — “this repository definition is approved.”
2. **Index signature** — “this list of package names, versions, and digests is
   approved.”
3. **Upatch signature** — “this code may enter the kernel.”

They are separate checks. Passing one does not imply the others. `[docs]`

## What the target does

1. Boots with, or activates, a signed config image containing:
   - `etc/shirudo/bpm/registries.d/<name>.conf`;
   - `etc/shirudo/bpm/keys/<name>.der`;
   - optionally the upatch-tree subscription and node labels.
2. `bpm repo update` fetches the index and its signature, verifies the
   signature against the repository certificate, and caches the index.
3. `bpm install <name>/<package>` resolves the package through that index,
   checks the package digest/certificate, and loads the upatch through the
   signed loader path.
4. `bpm upgrade` moves an installed package to a newer version in the cached
   index.
5. The timer runs `repo update` and `upgrade` about once a minute while the
   target is up. `[repo]`

A direct `bpm install oci://…:<tag>` is different: no signed index covers it.
The registry decides which bytes that tag names. The upatch signature still
matters, but the index-level approval is absent. `[docs]`

## What the proof adds

The optional proof:

```bash
bash shirudo-lab e2e-registry-index
```

- builds a signed config image with a repository definition;
- activates it on a disposable target;
- runs `bpm repo update`;
- installs by repository name;
- pushes a newer version and lets the timer/service upgrade it;
- corrupts the index and proves the target refuses it;
- uninstalls and verifies TPM evidence.

Exact cases, logs, and evidence: [Signed-index delivery E2E](registry-index.md).

## What it does not prove

- A production repository, CA, or key hierarchy.
- TLS/auth in this proof; that is the separate `e2e-registry-tls` proof.
- That the package is **safe**, only that it is signed by a trusted key and was
  admitted by the tested policy.
- Fleet scale, rollback policy, or a real update window.
- That the timer is the only way a package can arrive; direct install remains
  possible and is a separate trust decision.

## Why this is advanced

The core proof answers “does a signed shield load and block the attack?” The
signed-index proof answers “how does a target learn about a new shield?” That is
one layer further from the kernel and one layer closer to operations. It is
worth learning after the core result, not before it. `[inference]`

## Sources

- Upstream [Deliver packages](https://docs.shirudo.dev/operate/run/deliver-packages.html) `[docs]`
- Upstream [OCI registries](https://docs.shirudo.dev/concepts/background/oci.html) `[docs]`
- Pinned source `Documentation/operate/run/deliver-packages.rst` `[repo]`
- Lab probe: `lab/2026-12-05-remaining-gap-feasibility.md` `[repo]`
