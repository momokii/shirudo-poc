#!/usr/bin/env bash
# Case-specific configuration for the full-E2E selector.
# shellcheck shell=bash
#
# Only cases with a deterministic reproducer/probe belong here. Catalog-only
# cases stay in cases/cases.tsv and are listed by scripts/cases.sh.

CASE="${CASE:-cve-2026-31431}"

case "$CASE" in
cve-2026-31431)
	CASE_CVE="CVE-2026-31431"
	CASE_KIND="mitigation"
	CASE_STATUS="full-e2e"
	UPATCH_NAME="cve-2026-31431-alg-splice-block"
	UPATCH_SRC="upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/mitigation/cve-2026-31431-alg-splice-block.bpf.c"
	REPRO="/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-repro.py"
	PROBE="/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-splice-probe.py"
	EXPECT_AFTER_PROBE="SPLICE_BLOCKED"
	CASE_EXPERIMENT="CVE-2026-31431 - the failed-decrypt write-back is reachable only when foreign page-cache pages are aliased into an AF_ALG socket by a zero-copy splice"
	CASE_FIX="precise signed BPF LSM upatch $UPATCH_NAME refuses AF_ALG MSG_SPLICE_PAGES; ordinary copying sendmsg stays allowed"
	CASE_SUCCESS="with the fix loaded the same attack is BLOCKED and the precise probe is SPLICE_BLOCKED; after unload the before state returns; the TPM measures both changes"
	;;
cve-2026-31431-broad)
	CASE_CVE="CVE-2026-31431"
	CASE_KIND="mitigation"
	CASE_STATUS="full-e2e"
	UPATCH_NAME="cve-2026-31431-af-alg-block"
	UPATCH_SRC="upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/mitigation/cve-2026-31431-af-alg-block.bpf.c"
	REPRO="/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-repro.py"
	PROBE="/workspace/shirudo/upatches/kernel-cve/sources/cve-2026-31431-crypto-algif-aead-copy-fail/reproducer/cve-2026-31431-splice-probe.py"
	EXPECT_AFTER_PROBE="UNSUPPORTED"
	CASE_EXPERIMENT="CVE-2026-31431 - broad alternative mitigation: refuse every AF_ALG socket, which also removes ordinary AF_ALG use"
	CASE_FIX="broad signed BPF LSM upatch $UPATCH_NAME refuses AF_ALG at socket_create; it is effective but takes AF_ALG away wholesale"
	CASE_SUCCESS="with the fix loaded the reproducer is BLOCKED and the probe reports UNSUPPORTED (no AF_ALG interface); this is a coarse result, unlike the precise case"
	;;
custom)
	: "${CUSTOM_UPATCH_NAME:?custom source runner requires CUSTOM_UPATCH_NAME}"
	: "${CUSTOM_SOURCE:?custom source runner requires CUSTOM_SOURCE}"
	: "${CUSTOM_REPRO:?custom source runner requires CUSTOM_REPRO}"
	: "${CUSTOM_PROBE:?custom source runner requires CUSTOM_PROBE}"
	: "${CUSTOM_EXPECT:?custom source runner requires CUSTOM_EXPECT}"
	CASE_CVE="${CUSTOM_CVE:-imported}"
	CASE_KIND="imported-bpf"
	CASE_STATUS="full-e2e"
	UPATCH_NAME="$CUSTOM_UPATCH_NAME"
	UPATCH_SRC="$CUSTOM_SOURCE"
	REPRO="$CUSTOM_REPRO"
	PROBE="$CUSTOM_PROBE"
	EXPECT_AFTER_PROBE="$CUSTOM_EXPECT"
	CASE_EXPERIMENT="Imported BPF source, compiled and tested in the disposable lab target"
	CASE_FIX="signed imported upatch; the target must refuse the tested path while it is loaded"
	CASE_SUCCESS="with the imported fix loaded the reproducer is BLOCKED and the probe prints $CUSTOM_EXPECT; after unload the before state returns; the TPM measures both changes"
	;;
*)
	die "CASE '$CASE' is not a full-E2E case; run 'bash shirudo-lab cases' or 'bash shirudo-lab case-info --case <id>'"
	;;
esac

export CASE_CVE CASE_KIND CASE_STATUS UPATCH_NAME UPATCH_SRC REPRO PROBE
export EXPECT_AFTER_PROBE CASE_EXPERIMENT CASE_FIX CASE_SUCCESS
