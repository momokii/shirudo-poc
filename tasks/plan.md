# Plan: registry negative tests — V1

1. Add a negative E2E script using the existing local registry and target.
2. Build trusted, rogue, tampered, and wrong-unload artifacts.
3. Assert refusal, no loaded state, shield-still-active, and recovery.
4. Verify TPM evidence and clean up.
5. Document the negative matrix and add `make e2e-registry-negative`.
6. Run docs-check, lint, CLI smoke, and the new E2E.
