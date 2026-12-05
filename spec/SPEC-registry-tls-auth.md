# Spec Delta: registry TLS and auth — V1

Status: implemented

## Objective

Exercise the registry path with HTTPS and Basic authentication, and prove the
target refuses a pull when either is wrong. The current positive registry proof
is HTTP with no auth.

## Current behavior

`e2e-registry` and `e2e-registry-negative` use the upstream fixture over HTTP
with no authentication. TLS and credentials are untested.

## New behavior

A local TLS terminator with Basic auth sits in front of the existing HTTP
fixture. One target VM:

1. pushes and pulls a trusted package over HTTPS with credentials;
2. refuses a pull with no credentials;
3. refuses a pull with the wrong CA;
4. installs the trusted package after those refusals, blocks the reproducer,
   uninstalls, restores the before state, and verifies TPM evidence.

## Success criteria

- Operator push succeeds through `https://127.0.0.1:5443` with the lab CA and
  credentials.
- Target install succeeds through `https://10.0.2.2:5443` with the same CA and
  credentials.
- Missing credentials and wrong CA each exit non-zero and load nothing.
- The good install still works; TPM `verdict: ok`.
- The HTTP fixture is unchanged and remains the backend.

## Boundaries

- Always: throwaway CA/key/credentials, localhost/10.0.2.2 only, clean up.
- Ask first: changing the fixture or target image.
- Never: present this as production TLS/auth; use real credentials.

## Out of scope (deferred)

- Bearer-token/OIDC auth and credential helpers.
- Client certificates/mTLS.
- Signed-index subscription and timers.
- Production registry HA, rate limits, or audit integration.

## Open questions

None; the proxy only terminates TLS and enforces Basic auth.
