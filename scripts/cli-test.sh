#!/usr/bin/env bash
# Smoke tests for the unified bash shirudo-lab entry point. No Docker or VM needed.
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

check "help" bash shirudo-lab help
check "help e2e-multi" bash shirudo-lab help e2e-multi
check "help e2e-registry-index" bash shirudo-lab help e2e-registry-index
check "cases" bash shirudo-lab cases
check "case-info" bash shirudo-lab case-info --case cve-2026-31431-broad
check "case-info full detail" bash shirudo-lab case-info --case cve-2026-31431
check "case-info catalog detail" bash shirudo-lab case-info --case cve-2025-71093
while IFS=$'\t' read -r id _cve _kind _status _upatch _notes; do
	[[ "$id" == "id" || -z "$id" ]] && continue
	if bash shirudo-lab case-info --case "$id" >/dev/null 2>&1; then
		printf 'cli: ok: case-info %s\n' "$id"
	else
		printf 'cli: FAIL: case-info %s\n' "$id" >&2
		fail=1
	fi
done <cases/cases.tsv
if (cd /tmp && bash "$ROOT/shirudo-lab" help >/dev/null 2>&1); then
	printf 'cli: ok: bash gateway from outside the repo\n'
else
	printf 'cli: FAIL: bash gateway from outside the repo\n' >&2
	fail=1
fi

out="$(bash shirudo-lab --dry-run e2e --case cve-2026-31431-broad)"
grep -Fq 'CASE=cve-2026-31431-broad' <<<"$out" || { printf 'cli: FAIL: global dry-run/case\n' >&2; fail=1; }
grep -Fq 'CORE E2E' <<<"$out" || { printf 'cli: FAIL: canonical bash gateway\n' >&2; fail=1; }

out="$(bash shirudo-lab case-info --case cve-2026-31431)"
grep -Fq 'What happens in the proof' <<<"$out" || { printf 'cli: FAIL: full case detail\n' >&2; fail=1; }

out="$(bash shirudo-lab case-info --case cve-2025-71093)"
grep -Fq 'Why it is catalog-only' <<<"$out" || { printf 'cli: FAIL: catalog case detail\n' >&2; fail=1; }

out="$(bash shirudo-lab help)"
grep -Fq 'Start here' <<<"$out" || { printf 'cli: FAIL: help start block\n' >&2; fail=1; }
grep -Fq 'What do you want to prove?' <<<"$out" || { printf 'cli: FAIL: help proof map\n' >&2; fail=1; }

out="$(bash shirudo-lab help e2e-registry-index)"
grep -Fq 'What it does' <<<"$out" || { printf 'cli: FAIL: proof help what\n' >&2; fail=1; }
grep -Fq 'Does not prove' <<<"$out" || { printf 'cli: FAIL: proof help limits\n' >&2; fail=1; }
grep -Fq 'docs/registry-index.md' <<<"$out" || { printf 'cli: FAIL: proof help docs\n' >&2; fail=1; }

out="$(bash shirudo-lab --dry-run e2e-multi --count 3 --no-keep --per-vm 5 --reserve 2)"
grep -Fq 'VM_COUNT=3' <<<"$out" || { printf 'cli: FAIL: multi count\n' >&2; fail=1; }
grep -Fq 'KEEP_VMS=0' <<<"$out" || { printf 'cli: FAIL: multi keep\n' >&2; fail=1; }
grep -Fq 'MEM_PER_VM_GB=5' <<<"$out" || { printf 'cli: FAIL: multi memory\n' >&2; fail=1; }

out="$(bash shirudo-lab --dry-run e2e-registry --targets 3 --port 5056 --keep-vm --keep-registry)"
grep -Fq 'REGISTRY_VM_COUNT=3' <<<"$out" || { printf 'cli: FAIL: registry targets\n' >&2; fail=1; }
grep -Fq 'REGISTRY_PORT=5056' <<<"$out" || { printf 'cli: FAIL: registry port\n' >&2; fail=1; }
grep -Fq 'KEEP_VM=1' <<<"$out" || { printf 'cli: FAIL: registry keep VM\n' >&2; fail=1; }
grep -Fq 'KEEP_REGISTRY=1' <<<"$out" || { printf 'cli: FAIL: registry keep fixture\n' >&2; fail=1; }

if bash shirudo-lab clean >/dev/null 2>&1; then
	printf 'cli: FAIL: clean accepted without --confirm\n' >&2
	fail=1
else
	printf 'cli: ok: clean requires --confirm\n'
fi

if bash shirudo-lab definitely-not-a-command >/dev/null 2>&1; then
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
