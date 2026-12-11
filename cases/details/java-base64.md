## What this case is

A Java agent that mitigates the x64 AVX-512 Base64 tail-underflow, inside a JVM.
It is not a kernel BPF LSM shield. `[repo]`

## Why it is catalog-only

It needs a JVM and the upstream Java test/demo environment. The kernel E2E boots
a bpf-next guest and runs a C/Python reproducer; that is the wrong harness for a
Java agent. `[repo]`

## What a real proof would need

The upstream Java demo, a deterministic input that triggers the tail-underflow
before the agent, and a probe showing the same input is handled safely after it.

## Run it

```bash
bash shirudo-lab case-info --case java-base64
```

This lab does not fake a kernel E2E for it.

## Read more

- [Selectable cases](../../docs/cases.md)
- Upstream java-base64 README `[repo]`
