#!/usr/bin/env bash
# List the case catalog, or show one row.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FILE="$ROOT/cases/cases.tsv"

if [[ ! -f "$FILE" ]]; then
	printf 'cases: missing %s\n' "$FILE" >&2
	exit 1
fi

if [[ -n "${1:-}" ]]; then
	row="$(awk -F '\t' -v id="$1" 'NR > 1 && $1 == id {print}' "$FILE")"
	if [[ -z "$row" ]]; then
		printf 'cases: unknown case: %s\n' "$1" >&2
		exit 1
	fi
	printf 'id:      %s\n' "$(awk -F '\t' '{print $1}' <<<"$row")"
	printf 'cve:     %s\n' "$(awk -F '\t' '{print $2}' <<<"$row")"
	printf 'kind:    %s\n' "$(awk -F '\t' '{print $3}' <<<"$row")"
	printf 'status:  %s\n' "$(awk -F '\t' '{print $4}' <<<"$row")"
	printf 'upatch:  %s\n' "$(awk -F '\t' '{print $5}' <<<"$row")"
	printf 'notes:   %s\n' "$(awk -F '\t' '{print $6}' <<<"$row")"
	details="$ROOT/cases/details/$1.md"
	[[ -s "$details" ]] || {
		printf 'cases: missing detail file %s\n' "${details#"$ROOT/"}" >&2
		exit 1
	}
	printf '\n'
	cat "$details"
else
	printf '%-28s %-18s %-14s %-13s %s\n' 'id' 'cve' 'kind' 'status' 'upatch'
	while IFS=$'\t' read -r id cve kind status upatch notes; do
		[[ "$id" == "id" ]] && continue
		printf '%-28s %-18s %-14s %-13s %s\n' "$id" "$cve" "$kind" "$status" "$upatch"
		: "$notes"
	done <"$FILE"
	printf '\nDetails: bash shirudo-lab case-info --case <id>\n'
fi
