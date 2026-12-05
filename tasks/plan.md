# Plan: registry TLS/auth — V1

1. Add a local TLS + Basic-auth terminator in front of the HTTP fixture.
2. Generate a throwaway CA/server cert with SANs for 127.0.0.1 and 10.0.2.2.
3. Push and pull a trusted package through HTTPS with credentials.
4. Prove missing credentials and a wrong CA are refused with no load.
5. Prove recovery, block/uninstall, and TPM evidence.
6. Document the boundary and add CLI/Make targets.
7. Run docs-check, lint, CLI smoke, and the new E2E.
