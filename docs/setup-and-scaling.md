# Setup, usage patterns, and multiple targets

This page answers four practical questions:

1. **What do I actually set up?**
2. **What is each piece for?**
3. **What does a good usage pattern look like?**
4. **How does this change when I protect many VMs or machines?**

It is a production-oriented synthesis, not a replacement for the official
[deployment checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html).
The `make e2e` lab is a simplified single-VM proof; see
[Lab vs production](using-shirudo.md#9-lab-vs-production).

> New to the terms? Read [Shirudo explained simply](explained-simply.md) and the
> [glossary](glossary.md). For the component reference, see
> [Components](components.md). For ownership and the full process, see
> [How Shirudo works end to end](end-to-end-process.md).

## The short answer

A Shirudo setup has **one operator side**, **one or more registries**, and **one
or more targets**. Your application is separate from all three `[inference]`.

- The **operator** is a build/signing host with the private key. It is not a
  daemon and does not manage the fleet. One operator can sign for many targets
  `[docs]`.
- A **target** is a Linux machine or VM with TPM 2.0, the required bpf-next
  kernel, and a measured boot chain. Each VM is its own target `[docs]`.
- A **registry** stores signed packages, indexes, and trees. Targets pull from
  it; the operator does not push to targets `[docs]`.
- The **application** runs on the target separately. Shirudo is a host/kernel
  and boot layer, not a library inside the app and not a per-app sidecar
  `[inference]`.

## 1. What you set up

### Shared, one-time pieces

| Piece | What it is for |
|---|---|
| Operator host/package | Builds, signs, publishes, and verifies; holds the private key `[docs]` |
| Signing key and certificate | The root of the approval decision; targets trust the public certificate `[docs]` |
| OCI registry | Holds signed packages, repository index, and tree `[docs]` |
| Runtime image | Shared read-only executable and bootstrap trust `[docs]` |
| Config image template | Repositories, certificates, tree subscription, labels, export settings `[docs]` |
| Upatch tree | Signed, ordered add/delete operations with selectors `[docs]` |
| Monitoring/collector (optional) | Receives status and map snapshots over OTLP `[docs]` |
| Inventory/image scanning (external) | Tells you which target runs what; Shirudo keeps no fleet inventory `[docs]` |

### Per target or per VM

| Piece | What it is for |
|---|---|
| VM/host with TPM 2.0 | The target's identity and measurement root `[docs]` |
| bpf-next kernel + patches | Required signed-loader ABI and BPF LSM `[docs]` |
| Signed UKI + initrd | Measured boot and `shirudo init` before workloads `[docs]` |
| Target package + dracut | Binary, initrd module, units, timers, udev rule `[docs]` |
| Runtime and config images | Read-only executable and signed operational settings `[docs]` |
| Unit drop-ins | Make services run the binary from the runtime image `[docs]` |
| Node labels | Select which tree operations apply `[docs]` |
| TPM enrollment and attestation | Record the AK/EK and verify evidence per target `[docs]` |
| Backup and monitoring | Per-target `/var/lib/shirudo` and health signals `[docs]` |

### Per change or per rollout

| Change | Reboot? | What you do |
|---|---|---|
| New/updated upatch | No | Build/sign, package, publish, append to tree; targets pull `[docs]` |
| Unload/rollback an upatch | No | Publish a signed unload directive or delete operation `[docs]` |
| New config image | No | Sign a new config; `shirudo image update` `[docs]` |
| New shirudo runtime | Yes | New runtime image, initrd, UKI, reboot `[docs]` |
| New kernel | Yes | New initrd, UKI, reboot; archived upatches must load `[docs]` |

## 2. What each piece is for

This is the one-line version. [Components](components.md) has the full detail.

| Piece | Function | Not |
|---|---|---|
| Operator | Sign and publish; verify offline | A control plane or fleet manager |
| `shirudo-build` | Signing, clang, image generation | Installed on the target |
| Upatch | Signed BPF loader + payload + metadata | A kernel module or full kernel update |
| `.bee` package | Versioned package for delivery | A running service |
| Registry/index/tree | Signed delivery and selection | A trusted control plane |
| Runtime image | Trusted executable + bootstrap trust | The host root filesystem |
| Config image | Signed operational settings | A local `/etc` file |
| UKI/initrd | Measured boot + early enforcement | A normal distro initrd |
| TPM register/eventlog | Measurement and evidence | Proof that a shield is correct |
| systemd timers | Pull, export, reconcile | A daemon |
| Application | Your workload | Part of Shirudo |

## 3. Three useful patterns

### Pattern A: One disposable VM (this lab)

```text
Operator container → local file → one QEMU target VM → TPM evidence
```

Use it to learn, test a new upatch, or reproduce a specific CVE. The lab uses a
test key, `swtpm`, and a direct file copy. This is not production `[inference]`.

### Pattern B: A small team or staging group

```text
One operator host + one registry
  ├── VM dev-1   (label env=dev)
  ├── VM stage-1 (label env=stage)
  └── VM stage-2 (label env=stage)
```

One operator signs; the same runtime image is reused; config images carry the
repository/tree/labels per group; each VM has its own TPM and attests
separately `[inference]`.

### Pattern C: A fleet with a canary ring

```text
Operator/CI → canary registry → canary VMs
                    ↓ verify
             fleet registry → production VMs
```

Publish to a registry that only canary targets follow before the fleet registry
`[docs]`. Use labels/selectors for groups, but remember that a target that skips
an operation never applies it later `[docs]`. If a target must be able to receive
an operation later, publish a new operation/tree for it.

## 4. Multiple VMs: what is shared and what is per VM

| Item | Shared across VMs? | Why |
|---|---|---|
| Operator host/key | Yes, one operator can serve many targets `[docs]` | The operator is stateless and keeps no inventory |
| Registry/index/tree | Yes | Targets pull independently `[docs]` |
| Runtime image | Usually yes | It is the same executable/bootstrap for a group `[docs]` |
| Config image | By group | It carries repositories, tree subscription, and labels `[docs]` |
| Signed UKI/kernel | By group/image | Depends on kernel, config, and boot chain `[docs]` |
| TPM and attestation key | **No, per VM** | Each target has its own TPM and evidence `[docs]` |
| Node labels | Per config image/group | Labels come from the signed config image `[docs]` |
| `/var/lib/shirudo` | **No, per VM** | Eventlog, archive, package/tree state are target-local `[docs]` |
| Backup/monitoring | **No, per VM** | Each target has its own state and health `[docs]` |
| Application | Per VM/team | The app is deployed separately `[inference]` |

You do **not** need one operator per VM. One operator/team/key can sign for a
fleet `[docs]`. You do need to provision, enroll, attest, back up, and monitor
each target `[docs]`.

```mermaid
flowchart LR
    O["Operator host
private key + build/sign"] -->|signed packages| R[("OCI registry
signed index/tree")]
    R -->|pull| C["Canary VM
vTPM + UKI"]
    R -->|pull| P1["Production VM 1
vTPM + UKI"]
    R -->|pull| P2["Production VM 2
vTPM + UKI"]
    C -.->|TPM evidence| O
    P1 -.->|TPM evidence| O
    P2 -.->|TPM evidence| O
    C --> AC["Canary app"]
    P1 --> A1["App"]
    P2 --> A2["App"]
```

One operator and one registry can serve many VMs. Each VM is its own target with
its own TPM and evidence; config images group VMs by labels; the application is
separate `[inference]`.

## 5. A golden image for VM targets

For bare metal, public cloud, Kubernetes, containers, and edge, see
[Deployment environments and readiness](environments.md).

A practical pattern is to build a **golden target image** for a group, then create
each VM from it `[inference]`:

1. Install the required kernel, target package, dracut module, and unit drop-ins.
2. Put the runtime and config images in the expected location.
3. Build and sign the UKI with the required command line.
4. Boot one VM and verify `Status: ok`, `Bound in: initrd`, and `Pending: no`.
5. Give each new VM its **own vTPM/TPM state** and enroll/attest it separately.

Rules and cautions:

- Every target needs TPM 2.0 `[docs]`. In a VM, that means a virtual TPM.
- Do **not** copy one VM's TPM state to another VM. An attestation key is supposed
  to live in one specific TPM; duplicating the state duplicates the identity
  `[inference]`.
- Validate the first boot and attestation for each VM. A golden image is a
  provisioning shortcut, not a substitute for per-target evidence `[inference]`.
- The hypervisor is part of the trust environment. If it is compromised, the
  guest's claims are not trustworthy `[inference]`.
- The signed runtime image must contain only what is meant to have runtime
  authority. Do not add shells, interpreters, or debuggers to it `[docs]`.

## 6. Labels, config images, and selectors

A config image carries the target's repository definitions, certificates, tree
subscription, node labels, and export settings. Its root hash is signed `[docs]`.
That means:

- **Group by labels.** If VMs need different labels (for example `env=dev`,
  `env=prod`, `role=web`), build a config image per group `[inference]`.
- **Avoid per-VM unique labels** in the config image unless you really need a
  per-VM config image. Use your external inventory for unique identity
  `[inference]`.
- A tree operation can select on kernel release, build ID, architecture, kernel
  configuration, and node labels `[docs]`. One tree can serve a mixed fleet.
- An operation that does not select a target is skipped, and the target moves
  past it permanently. Changing labels later does not apply the skipped
  operation `[docs]`. Publish a new operation for the target instead.
- For canary rollout, publishing to a canary registry is more reliable than
  relying on a label change after an operation was skipped `[docs]`.

## 7. Staged rollout and rollback

- **Upatch rollout:** publish the new package/index or tree operation. Targets
  pull on their timers; a version reaches a target within about a minute, and the
  load is measured `[docs]`.
- **Canary:** publish to a registry that only canary targets follow, or use a
  tree reference/label ring. Verify behavior and TPM evidence before the fleet
  `[docs]`.
- **Rollback an upatch:** publish the signed unload directive (or delete
  operation) and let targets pull it `[docs]`.
- **Runtime or kernel upgrade:** requires a new runtime image/initrd/UKI and a
  reboot. Keep the previous UKI as a boot entry and try it on a canary target
  first `[docs]`.
- **Config change:** sign a new config image and run `shirudo image update`; no
  reboot `[docs]`.

## 8. Capacity: how many VMs can one setup serve?

There is no single "maximum number of VMs". Compute it from three things: registry
load, collector load, and per-target resources `[docs]`.

### Registry load

For N targets following R repositories and one tree, a registry sees about:

```text
N × (3R + 3) requests per minute
```

With bearer-token authentication, triple that. Every target downloads the index
and tree payload in full; there is no conditional request `[docs]`.

Example: 10 targets, 2 repositories → `10 × (3×2 + 3) = 90` requests/min, or
270/min with token auth. A registry that boots all VMs together sees them poll
together, because the timers have no random delay `[docs]`.

### Collector load

For N targets with M exported maps each, a collector sees about:

```text
N × (12 × M + 1) requests per minute
```

That is one keepalive per target per minute plus about 12 map-export requests per
map `[docs]`.

Example: 10 targets with 2 exported maps → `10 × (12×2 + 1) = 250` requests/min.

### Per-target footprint

The project's test VM measurements give an order of magnitude `[docs]`:

| Item | Per target |
|---|---|
| Runtime image | 15 MiB default + 128 KiB hash tree |
| Config image | 1 MiB default + 16 KiB hash tree |
| `/var/lib/shirudo` after first boot | 22 KiB |
| Eventlog | 1.9 KiB per boot, 350 B per load/unload, never shortened |
| `/run/shirudo` tmpfs | 16 MiB limit |

The eventlog has an 8 MiB reader limit. With 100 upatches and 20-character
names, it can fill in about 600 boots; plan monitoring and `eventlog.max_bytes`
`[docs]`.

### Attach-point limits

The kernel bounds how many BPF programs can attach at one point. Shirudo's own
guards occupy many LSM hooks; on x86-64 an LSM upatch has roughly 34–36 slots
left on the hooks Shirudo uses. A load that exhausts a trampoline fails with
`E2BIG` (or `EBUSY` for `netfilter`) `[docs]`. The number of simultaneous shields
is not unlimited; test on the target kernel.

## 9. Attestation, inventory, and monitoring across VMs

- Each target has its own TPM, attestation key, endorsement key, and evidence.
  Enroll and verify each one `[docs]`.
- The operator can verify evidence offline; it does not need a fleet server
  `[docs]`.
- Shirudo keeps **no fleet inventory and no vulnerability scanner**. You need
  your own CMDB, image scanning, or advisory matching to decide which VM needs
  which shield `[docs]`.
- The reference backend is optional. It can ingest keepalives, check TPM quotes,
  and expose which nodes run a vulnerable package/kernel and whether a shield
  covers them `[docs]`.
- Monitor the `status` field, tamper counters, missing keepalives, and
  attestation results. Do not alert on a command's exit status alone `[docs]`.

## 10. A worked example: three VMs

Goal: one canary VM and two production web VMs.

| VM | Labels | Follows | Purpose |
|---|---|---|---|
| `web-canary` | `env=canary`, `role=web` | canary registry/tree | Try new shields first |
| `web-1` | `env=prod`, `role=web` | fleet registry/tree | Production |
| `web-2` | `env=prod`, `role=web` | fleet registry/tree | Production |

Setup:

1. **One operator host** with the signing key and operator package.
2. **One registry** (or two: canary and fleet) with the signed index and tree.
3. **Shared runtime image** for the web group; **config images** for `env=canary`
   and `env=prod` (different labels/subscriptions).
4. **Three VMs**, each with its own vTPM, kernel/UKI, target package, and images.
5. **Three attestations**: record each VM's AK/EK and expected PCR/register.
6. **One external inventory/scanning source** to know which VM needs a shield.

Rollout:

1. Build/sign the upatch and publish it to the canary registry/tree.
2. `web-canary` pulls it; run the reproducer/workload; check `BLOCKED` and
   `verdict: ok`.
3. Publish to the fleet registry/tree.
4. `web-1` and `web-2` pull; verify behavior and evidence.
5. If something is wrong, publish the signed unload directive; targets pull it.

Do not rely on changing `web-1`'s label to `env=canary` after it skipped a canary
operation; skipped operations stay skipped `[docs]`. Use a new operation/tree for
the target.

## 11. What not to do

- Do not run the target as a normal container. It needs its own kernel, TPM, and
  measured boot `[inference]`.
- Do not give multiple VMs the same TPM state or copy a target's TPM to clone it
  `[inference]`.
- Do not expect the operator to push to targets; delivery is pull-based `[docs]`.
- Do not expect Shirudo to inventory your VMs or scan them for CVEs `[docs]`.
- Do not put shells, interpreters, or debuggers in the runtime image `[docs]`.
- Do not assume immediate rollout; timers are about a minute, and targets that
  boot together poll together `[docs]`.
- Do not assume changing labels re-applies skipped tree operations `[docs]`.
- Do not use one operator key for unrelated trust domains without a key-custody
  decision `[docs]`.
- Do not treat a signature as proof that a shield works; test the exploit and the
  workload `[docs]`.

## 12. Setup checklist

### Shared

- [ ] Operator host/package and key custody decided
- [ ] Registry, index, and tree strategy
- [ ] Runtime image and config image templates
- [ ] Monitoring/collector and external inventory
- [ ] Attestation verifier and expected-state recording

### Per VM

- [ ] TPM 2.0/vTPM unique to the VM
- [ ] Required kernel + signed UKI/initrd
- [ ] Target package, dracut module, drop-ins
- [ ] Runtime and config images
- [ ] Labels and tree subscription
- [ ] First boot `Status: ok`, `Bound in: initrd`, `Pending: no`
- [ ] AK/EK enrollment and expected PCR/register
- [ ] Backup/monitoring

### Per change

- [ ] Build/sign upatch and unload directive
- [ ] Test on a disposable/canary target
- [ ] Package/publish/tree append
- [ ] Canary rollout and evidence check
- [ ] Fleet rollout and evidence check
- [ ] Rollback plan (unload or previous UKI)

## 13. Run the multi-VM proof

The lab has a local version of the canary + production pattern:

```bash
make e2e-multi                 # two VMs
make e2e-multi VM_COUNT=3     # canary + two production VMs
make e2e-multi CASE=cve-2026-31431-broad VM_COUNT=2
```

It builds and signs the upatch once, boots each VM with its own vTPM, runs the
same behavioural assertions on every target, and verifies each target's
evidence offline. It copies the artifact over a 9p share; it does not use a real
traffic splitter. A separate `make e2e-registry` proof adds a direct OCI tag
install from a local registry fixture. A second proof,
`make e2e-registry-index`, covers a signed config image, signed index, install
by repository name, and timer/service upgrade on one target. Multi-target
subscription, rollout policy, and registry scale remain outside the lab. See
[Multi-VM E2E lab](multi-vm-poc.md),
[Local OCI registry E2E](registry-e2e.md), and
[Signed-index delivery E2E](registry-index.md).

## 14. References

- [Operator and target](https://docs.shirudo.dev/concepts/operator-and-target.html)
- [Install Shirudo](https://docs.shirudo.dev/start/install.html)
- [Deployment checklist](https://docs.shirudo.dev/operate/deploy/deployment-checklist.html)
- [Scalability](https://docs.shirudo.dev/operate/plan/scalability.html)
- [Overhead](https://docs.shirudo.dev/operate/plan/overhead.html)
- [Deliver packages](https://docs.shirudo.dev/operate/run/deliver-packages.html)
- [Attest targets](https://docs.shirudo.dev/operate/run/attest.html)
- [Upgrade Shirudo and the kernel](https://docs.shirudo.dev/operate/maintain/upgrade.html)
- [Back up, recover, and decommission](https://docs.shirudo.dev/operate/maintain/backup-recovery.html)
- [Backend exposure](https://docs.shirudo.dev/operate/backend/exposure.html)
- [Using Shirudo in a real deployment](using-shirudo.md)
- [Deployment environments and readiness](environments.md)
- [Components](components.md)
