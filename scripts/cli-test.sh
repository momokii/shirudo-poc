#!/usr/bin/env bash
# Smoke tests for the unified ./shirudo-lab entry point. No Docker or VM needed.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
fail=0

check() {
	local label="$1"
	shift
	if "$@" >/dev/null 2>&1; then
		printf 'cli: ok: %s\n' "$label"
	else
		printf 'cli: FAIL: %s\n' "$label" >&2
		fail=1
	fi
}

check "help" ./shirudo-lab help
check "help e2e-multi" ./shirudo-lab help e2e-multi
check "help e2e-registry-index" ./shirudo-lab help e2e-registry-index
check "cases" ./shirudo-lab cases
check "case-info" ./shirudo-lab case-info --case cve-2026-31431-broad

out="$(./shirudo-lab --dry-run e2e --case cve-2026-31431-broad)"
grep -Fq 'CASE=cve-2026-31431-broad' <<<"$out" || { printf 'cli: FAIL: global dry-run/case\n' >&2; fail=1; }
grep -Fq '== CORE E2E' <<<"$out" || { printf 'cli: FAIL: core proof banner\n' >&2; fail=1; }

out="$(./shirudo-lab help)"
grep -Fq 'Start here' <<<"$out" || { printf 'cli: FAIL: help start block\n' >&2; fail=1; }
grep -Fq 'What do you want to prove?' <<<"$out" || { printf 'cli: FAIL: help proof map\n' >&2; fail=1; }

out="$(./shirudo-lab help e2e-registry-index)"
grep -Fq 'What it does' <<<"$out" || { printf 'cli: FAIL: proof help what\n' >&2; fail=1; }
grep -Fq 'Does not prove' <<<"$out" || { printf 'cli: FAIL: proof help limits\n' >&2; fail=1; }
grep -Fq 'docs/registry-index.md' <<<"$out" || { printf 'cli: FAIL: proof help docs\n' >&2; fail=1; }

out="$(./shirudo-lab --dry-run e2e-multi --count 3 --no-keep --per-vm 5 --reserve 2)"
grep -Fq 'VM_COUNT=3' <<<"$out" || { printf 'cli: FAIL: multi count\n' >&2; fail=1; }
grep -Fq 'KEEP_VMS=0' <<<"$out" || { printf 'cli: FAIL: multi keep\n' >&2; fail=1; }
grep -Fq 'MEM_PER_VM_GB=5' <<<"$out" || { printf 'cli: FAIL: multi memory\n' >&2; fail=1; }

out="$(./shirudo-lab --dry-run e2e-registry --targets 3 --port 5056 --keep-vm --keep-registry)"
grep -Fq 'REGISTRY_VM_COUNT=3' <<<"$out" || { printf 'cli: FAIL: registry targets\n' >&2; fail=1; }
grep -Fq 'REGISTRY_PORT=5056' <<<"$out" || { printf 'cli: FAIL: registry port\n' >&2; fail=1; }
grep -Fq 'KEEP_VM=1' <<<"$out" || { printf 'cli: FAIL: registry keep VM\n' >&2; fail=1; }
grep -Fq 'KEEP_REGISTRY=1' <<<"$out" || { printf 'cli: FAIL: registry keep fixture\n' >&2; fail=1; }

if ./shirudo-lab clean >/dev/null 2>&1; then
	printf 'cli: FAIL: clean accepted without --confirm\n' >&2
	fail=1
else
	printf 'cli: ok: clean requires --confirm\n'
fi

if ./shirudo-lab definitely-not-a-command >/dev/null 2>&1; then
	printf 'cli: FAIL: unknown command accepted\n' >&2
	fail=1
else
	printf 'cli: ok: unknown command rejected\n'
fi

if [[ "$fail" -ne 0 ]]; then
	printf 'cli: FAIL\n' >&2
	exit 1
fi
printf 'cli: PASS\n'
