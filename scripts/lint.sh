#!/usr/bin/env bash
# Lightweight repository checks that do not require a running VM.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail=0

for script in "$ROOT"/scripts/*.sh "$ROOT/shirudo-lab"; do
	if ! bash -n "$script"; then
		printf 'lint: syntax error in %s\n' "${script#"$ROOT/"}" >&2
		fail=1
	fi
done

for required in \
	"$ROOT/README.md" \
	"$ROOT/AGENTS.md" \
	"$ROOT/CONTRIBUTING.md" \
	"$ROOT/SECURITY.md" \
	"$ROOT/LICENSE" \
	"$ROOT/Makefile" \
	"$ROOT/shirudo-lab" \
	"$ROOT/docs/cli.md" \
	"$ROOT/docs/start-here.md" \
	"$ROOT/docs/choose-your-path.md" \
	"$ROOT/docs/signed-index.md" \
	"$ROOT/docs/registry-index.md" \
	"$ROOT/docs/registry-negative.md" \
	"$ROOT/docs/registry-tls.md" \
	"$ROOT/scripts/docs-check.sh" \
	"$ROOT/docs/post-quantum-keys.md" \
	"$ROOT/docs/expectations.md" \
	"$ROOT/cases/cases.tsv" \
	"$ROOT/docs/explained-simply.md" \
	"$ROOT/docs/concepts.md" \
	"$ROOT/docs/glossary.md" \
	"$ROOT/docs/faq.md" \
	"$ROOT/docs/components.md" \
	"$ROOT/docs/using-shirudo.md" \
	"$ROOT/docs/use-cases-and-security-boundaries.md" \
	"$ROOT/docs/end-to-end-process.md" \
	"$ROOT/docs/environments.md" \
	"$ROOT/docs/setup-and-scaling.md" \
	"$ROOT/docs/multi-vm-poc.md" \
	"$ROOT/docs/memory-policy.md" \
	"$ROOT/docs/registry-e2e.md" \
	"$ROOT/docs/cases.md" \
	"$ROOT/docs/agent-authoring.md" \
	"$ROOT/docs/architecture.md" \
	"$ROOT/docs/shirudo-context.md" \
	"$ROOT/docs/agent-workflow.md" \
	"$ROOT/docs/verification.md" \
	"$ROOT/docs/reading-the-e2e-log.md" \
	"$ROOT/docs/operations.md" \
	"$ROOT/docs/host-baseline.md" \
	"$ROOT/docs/security.md" \
	"$ROOT/docs/troubleshooting.md" \
	"$ROOT/docs/contributing.md" \
	"$ROOT/examples/expected-output.md"; do
	if [[ ! -s "$required" ]]; then
		printf 'lint: missing or empty %s\n' "${required#"$ROOT/"}" >&2
		fail=1
	fi
done

if command -v shellcheck >/dev/null 2>&1; then
	if ! shellcheck -x -P "$ROOT/scripts" "$ROOT"/scripts/*.sh "$ROOT/shirudo-lab"; then
		fail=1
	fi
elif command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
	files=()
	for script in "$ROOT"/scripts/*.sh "$ROOT/shirudo-lab"; do
		files+=("/repo/${script#"$ROOT/"}")
	done
	if ! docker run --rm -v "$ROOT:/repo:ro" -w /repo \
		koalaman/shellcheck:stable -x -P /repo/scripts "${files[@]}"; then
		fail=1
	fi
else
	printf 'lint: shellcheck and Docker unavailable; ran bash -n only\n' >&2
fi

if grep -RInE 'BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9]{20,}' \
	"$ROOT/README.md" "$ROOT/AGENTS.md" "$ROOT/CONTRIBUTING.md" "$ROOT/SECURITY.md" "$ROOT/docs" "$ROOT/examples" "$ROOT/lab" "$ROOT/scripts" 2>/dev/null; then
	printf 'lint: possible secret pattern found\n' >&2
	fail=1
fi

if [[ "$fail" -ne 0 ]]; then
	printf 'lint: FAIL\n' >&2
	exit 1
fi

printf 'lint: PASS\n'
