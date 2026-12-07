# Use cases and security boundaries

> For a plain-language “what may I expect after the PoC?” page, read
> [What Shirudo can and cannot protect](expectations.md).

This page answers three practical questions:

1. **What is Shirudo genuinely useful for?**
2. **When is it not a good fit?**
3. **What are the limits of its security boundary?**

The use cases are from the official ["Who is shirudo for"](https://docs.shirudo.dev/start/who-is-shirudo-for.html)
page. The limits are from the
[security model](https://docs.shirudo.dev/security/security-model.html),
[threat model](https://docs.shirudo.dev/security/threat-model.html),
[hardening checklist](https://docs.shirudo.dev/operate/plan/hardening.html), and
[interoperability](https://docs.shirudo.dev/operate/plan/interoperability.html)
pages. Recommendations are marked `[inference]`.

> The lab proves one CVE primitive on one VM. This page is about the product in
> general, not only the lab.

## 1. What Shirudo is for

Shirudo is for teams that need to **change what runs in a Linux kernel while the
machine keeps running**, with proof of every change `[docs]`. That broad purpose
covers several concrete use cases.

| User | What they use Shirudo for |
|---|---|
| **Fleet/platform teams** | Block a vulnerable code path quickly, remove attack surface a workload does not need, sandbox containers/Pods, export runtime security/observability `[docs]` |
| **Security teams** | Kernel/userspace visibility, mitigations, hardening, telemetry to a SIEM/log store, TPM-signed evidence of what each target runs `[docs]` |
| **Embedded/edge makers** | Long-lived devices that reboot rarely; pull upatches on a timer; static target binary; ML-DSA-87 signatures `[docs]` |
| **Upatch authors** | Write plain BPF C, compile with clang, pass the verifier, use CO-RE; language models can help write/review it `[docs]` |
| **Teams containing workloads** | Confine containers, Kubernetes Pods, or LLM agents: which programs run, which files they write, which hosts they reach `[docs]` |
| **Security reviewers** | Read the security/threat model, check attestation evidence offline instead of trusting the target's self-report `[docs]` |

### The flagship use case: CVE stopgap

A kernel fix is public, but rolling it to every machine takes time. Shirudo lets
you block the vulnerable path in the running kernel until a fixed kernel (or a
kernel live patch) is in place `[docs]`.

It **complements** kernel live patching, which carries the fix itself, by blocking
the vulnerable path in a shorter time `[docs]`. It does **not** replace the kernel
update.

### Concrete examples in the upstream tree

The repository ships packages and tutorials for:

- **CVE mitigation/detection**: a precise `AF_ALG` splice block for
  CVE-2026-31431, plus detector-style upatches for other kernel CVEs `[repo]`.
- **Java agents**: signed agents for Base64 (Java4Shell) and SQL-injection
  guarding `[repo]`.
- **Application/container sandbox**: a signed policy demo with Apache + PHP `[repo]`.
- **Observability**: process exec, network activity, privilege changes,
  credential-file reads, exported over OTLP `[repo]`.
- **Live patching a kernel and a JVM**: one end-to-end tutorial closes two
  vulnerabilities without a reboot or JVM restart `[docs]`.
- **System hardening**: sandbox a vulnerable Apache/PHP workload `[docs]`.
- **Runtime observability**: collect exec/network/DNS/credential access `[docs]`.

## 2. When Shirudo is not a fit

The official page lists these limits `[docs]`:

- **No release.** `main` is the development branch; no format carries a
  compatibility promise yet.
- **Required target platform.** A target needs a bpf-next kernel with the
  signed-loader interface and Shirudo's kernel patches, TPM 2.0, and a UKI
  booted through `systemd-stub` with a systemd initrd built by dracut. There is
  no fallback for an older kernel.
- **Only signed upatches run BPF.** BPF-based agents, network plugins, and
  tracing tools such as bcc or bpftrace stay off an enforcing target, or their
  behavior must ship as upatches instead.
- **No fleet inventory, push channel, or remote management.** Targets pull from
  OCI registries; how an administrator reaches a target is outside Shirudo.
- **One Shirudo instance per host.**

It is also **not** a substitute for these `[docs]`:

| Not this | Why |
|---|---|
| Attack detection / EDR / antivirus | It does not judge what a upatch does; a signature proves origin, not correctness |
| Signature database | There is no pattern database; each upatch carries code |
| Vulnerability scanner / inventory | It does not know which hosts run which vulnerable packages `[inference]` |
| Kernel update or kernel hardening | It covers the gap; the kernel still needs the real fix |
| Fleet manager / control plane | The target is agentless; delivery is pull-based |
| Per-application sidecar or library | It is a target-level kernel and boot layer `[inference]` |
| Runtime LLM or agent | No model or inference runs on the target |

## 3. The security boundary in one picture

```mermaid
flowchart LR
    U["Upstream code + docs\nsupply chain"] --> O["Your operator host\nprivate key"]
    O -->|"signed artifacts"| R[("OCI registry\nuntrusted storage")]
    R -->|"pull"| B["Target boot chain\nUKI + Secure Boot"]
    B --> K["bpf-next kernel\n+ BPF LSM"]
    K --> P["TPM 2.0\nmeasurement + evidence"]
    K --> A["Your application\nseparate"]
    P -.->|"attestation"| O
```

The boundary is not "the container" or "the app". It is:

- the **operator key/host** that decides what may be signed;
- the **target boot chain + kernel + TPM** that verifies, enforces, and measures;
- the **registry** as untrusted storage;
- the **application** as a separate workload.

## 4. What Shirudo protects — and the limit

The security model states each goal and limit `[docs]`:

| Goal | Mechanism | Limit |
|---|---|---|
| Only signed BPF enters the kernel | Signed loader verified against the sealed `.bpf` keyring | Any artifact the key **ever** signed loads; in-kernel BPF and classic BPF are outside the gate |
| Enforcement stays attached | Detach/update/foreign attach commands refused; pins and descriptors guarded | Pins depend on the mount tree; a stopped runtime command keeps its descriptors |
| Only Shirudo changes its state | Seal labels on `/var/lib/shirudo`, keyring and authorized-process checks | Offline writes can bypass the seal |
| Every change is measured | Loads, unloads, revocations, tree operations extend a TPM NV register | Initial session-key enrollment trusts the initrd; the config PCR is not guarded |
| A verifier can tell what runs | TPM quote + register certification; `attest verify` offline | Only TPM-signed parts are evidence, and only if the verifier pins the key, binding, and expected state |
| Attempts leave a trace | Guards count refusals in a frozen map; status/keepalive reports | Some refusals move no counter; telemetry is the target's own account |
| Delivered content is authentic | Signed indexes, trees, configs; kernel verifies loaders and config roots | A registry can withhold or replay signed content |

### The main adversary

The adversary Shirudo is built against is **root on the target without the
signing key**: a compromised administrator, a container escape, an implant
`[docs]`. Capabilities do not stop it, so Shirudo ties authority to provenance:
a task gains runtime authority only by executing a file from the authenticated
runtime image `[docs]`.

Important limit: root can still run the runtime binary, so **the command
interface is the boundary**. Root can make Shirudo do anything a Shirudo command
does, and every change to the loaded set is measured `[docs]`.

## 5. What can bypass or weaken the boundary

These are the honest limits. Several are stated by the project itself `[docs]`.

| Bypass / weakening | What happens |
|---|---|
| **Kernel exploit or trusted signed kernel module** | Every check made inside that kernel is bypassed `[docs]` |
| **Compromised signing key or operator host** | The attacker can sign code that every target accepts `[docs]` |
| **Compromised boot chain / firmware** | The measured evidence reflects a compromised foundation; Shirudo assumes a trusted boot chain `[docs]` |
| **Compromised or malicious collector** | Telemetry is the target's own account; attestation is the real check `[docs]` |
| **Registry withholding or replaying content** | Availability/replay is possible; signatures prevent forgery `[docs]` |
| **Unpatched config PCR / initrd trust** | Initial enrollment trusts the initrd; config PCR is not guarded `[docs]` |
| **Offline writes to `/var/lib/shirudo`** | The seal does not stop an offline writer `[docs]` |
| **Wrong verifier flags** | Evidence is only meaningful with a pinned AK, binding PCRs, expected state, and expected config root `[docs]` |
| **Other BPF users** | BPF-based agents, CNI, bcc/bpftrace, and similar cannot load their programs on an enforcing target `[docs]` |
| **Container/Kubernetes target commands** | Target commands on the host; a container with seccomp may not run them `[docs]` |
| **Application compromise** | Shirudo is not the app; a vulnerable app can still be exploited within what its rules allow `[inference]` |
| **Signature is not correctness** | A signed upatch can still be a bad mitigation `[docs]` |

## 6. Attack surface: what is reduced, what remains

### Reduced by the design

- **No target daemon and no listening socket.** Every operation is a one-shot
  command or timer `[docs]`. This removes a long-running network service from the
  target.
- **Pull-based delivery.** The target fetches from a registry; there is no push
  channel or SSH integration `[docs]`.
- **No fleet control plane.** The operator is stateless and keeps no inventory
  `[docs]`.
- **Signed admission.** Only signed loaders enter the kernel, root included
  `[docs]`.
- **Immutable images.** Runtime/config images are dm-verity; the runtime image
  must not contain generic tools `[docs]`.

### Remaining or increased surface

- **Custom kernel and patches.** The bpf-next kernel with Shirudo's patches is a
  larger trusted computing base than a stock distribution kernel `[inference]`.
- **BPF LSM hooks.** Shirudo's own guards are BPF LSM programs; a bug in them or
  in the kernel is in scope `[docs]`.
- **Root command interface.** Root can run Shirudo's runtime binary; the command
  interface is the boundary, and changes are measured `[docs]`.
- **Operator host and key.** The key is the trust anchor; its custody and build
  supply chain are critical `[docs]`.
- **Boot chain and TPM.** Secure Boot, UKI, TPM 2.0, and the device path must be
  trustworthy `[docs]`.
- **Registry, collector, and network.** The registry is untrusted storage; the
  collector is outside the target; TLS 1.3 is used `[docs]`.
- **Container/Kubernetes interactions.** BPF-based CNI and device programs are
  refused; test the runtime `[docs]`.

## 7. What you must do

The security model lists duties that no code performs for you `[docs]`:

- Build and boot the kernel as the hardening checklist requires.
- Start every Shirudo unit from the runtime image; keep environment files empty.
- Verify each target with `shirudo attest verify`, always passing `--ak-name`,
  binding PCRs, expected state, and expected config root.
- Treat `shirudo status`, keepalives, and tamper counters as the target's own
  account; treat `tampered` as an incident.
- Keep the signing key safe; a compromised key is a compromised operator.
- Test the exploit and the workload, not only the happy path.
- Keep the application's own security work separate; Shirudo is not an app
  firewall or vulnerability scanner `[inference]`.

## 8. A practical "should I use it?" checklist

Use Shirudo when `[inference]`:

- [ ] you need a fast, signed kernel-level mitigation before a full update;
- [ ] you control the target kernel and boot chain (bpf-next + patches + UKI);
- [ ] every target has TPM 2.0 (or a vTPM);
- [ ] you can hold and protect an operator signing key;
- [ ] you need proof of what is loaded, not just a configuration file;
- [ ] a pull-based, agentless target fits your network;
- [ ] you can test the exploit and the real workload;
- [ ] you accept pre-release status and no compatibility promise.

Do not use it yet when `[inference]`:

- [ ] you only have stock distribution kernels or managed nodes you cannot change;
- [ ] there is no TPM/vTPM or measured boot;
- [ ] you need attack detection, a vulnerability scanner, or a signature database;
- [ ] you need a fleet inventory or central push/management plane;
- [ ] you need a compatibility guarantee or a stable release;
- [ ] you must run BPF-based CNI/agents/tracing on the same target;
- [ ] you cannot protect the operator key or the build supply chain;
- [ ] you need an application-level sidecar rather than a host/kernel layer.

## 9. What the lab proves, and what it does not

`make e2e` proves one CVE primitive on one disposable VM; `make e2e-registry`
adds a direct OCI tag install on two targets `[inference]`:

- a signed upatch loads and is measured;
- an unprivileged reproducer is blocked while the shield is loaded;
- unload restores the path;
- TPM evidence verifies offline.

It does **not** prove every use case above, a production boot chain, a physical
TPM, production-scale signed-index rollout, fleet behaviour, or that a shield
is a correct mitigation. A separate `e2e-registry-index` proof covers one-target
signed-index delivery. Use the official deployment and threat-model guidance for the rest.

## 10. Sources

- [Who is shirudo for](https://docs.shirudo.dev/start/who-is-shirudo-for.html)
- [Security model](https://docs.shirudo.dev/security/security-model.html)
- [Threat model](https://docs.shirudo.dev/security/threat-model.html)
- [Hardening checklist](https://docs.shirudo.dev/operate/plan/hardening.html)
- [Interoperability](https://docs.shirudo.dev/operate/plan/interoperability.html)
- [Example packages](https://docs.shirudo.dev/upatches/learn/examples.html)
- [Live patch a kernel and a JVM](https://docs.shirudo.dev/start/guides/live-patching.html)
- [Sandbox Vulnerable Apache](https://docs.shirudo.dev/start/guides/system-hardening.html)
- [Observe a target at runtime](https://docs.shirudo.dev/start/guides/runtime-observability.html)
- [How it works](https://docs.shirudo.dev/start/how-it-works.html)
- [System requirements](https://docs.shirudo.dev/operate/plan/system-requirements.html)
- [Concepts](concepts.md) — BPF, LSM, TPM, and measured boot
- [Multi-VM E2E lab](multi-vm-poc.md) — how the lab tests several targets
- [How Shirudo works end to end](end-to-end-process.md)
- [Environments and readiness](environments.md)
