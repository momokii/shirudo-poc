SHELL := /bin/bash
.DEFAULT_GOAL := help

IMAGE ?= shirudo-poc:2604
CONTAINER ?= shirudo-poc
VM_NAME ?= poc
E2E_VM_NAME ?= poc-e2e
CASE ?= cve-2026-31431
VM_COUNT ?= 2
REGISTRY_PORT ?= 5055
REGISTRY_VM_COUNT ?= 2
REGISTRY_TLS_PORT ?= 5443
NEGATIVE_VM_NAME ?= poc-negative
TLS_VM_NAME ?= poc-tls
INDEX_VM_NAME ?= poc-index
E2E_VM_NAMES ?=
KEEP_VMS ?= 1
MEM_PER_VM_GB ?= 4
MEM_RESERVE_GB ?= 2

export IMAGE CONTAINER VM_NAME E2E_VM_NAME CASE VM_COUNT E2E_VM_NAMES KEEP_VMS MEM_PER_VM_GB MEM_RESERVE_GB REGISTRY_PORT REGISTRY_VM_COUNT REGISTRY_TLS_PORT NEGATIVE_VM_NAME TLS_VM_NAME INDEX_VM_NAME

.PHONY: help bootstrap image up down vm vm-reset vm-list shell e2e e2e-multi e2e-registry e2e-registry-negative e2e-registry-tls e2e-registry-index registry-up registry-down registry-status cases case-info mem-report test test-cli docs-check lint clean distclean

help:
	@printf '%s\n' \
	  'Shirudo PoC Lab' \
	  '' \
	  '  make bootstrap   Clone the pinned upstream checkout' \
	  '  make image       Build the Docker image (FORCE=1 to rebuild)' \
	  '  make up          Start or reuse the lab container' \
	  '  make down        Stop the lab container' \
	  '  make vm          Boot a fresh test VM' \
	  '  make vm-reset    Recreate the test VM from scratch' \
	  '  make vm-list     List test VMs and their state' \
	  '  make shell       Open an interactive shell in the running VM' \
	  '  make e2e         Run the complete proof (fresh VM, attestation)' \
	  '  make e2e-multi   Prove the same upatch on VM_COUNT VMs (default 2)' \
	  '  make e2e-registry Prove build -> push -> target OCI install -> TPM' \
  '  make e2e-registry-negative Prove rogue signer, tamper, wrong unload are refused' \
  '  make e2e-registry-tls Prove HTTPS plus Basic auth, and TLS/auth refusals' \
  '  make e2e-registry-index Prove signed config -> signed index -> timer upgrade' \
	  '  make registry-up  Start the local OCI registry fixture' \
	  '  make registry-down Stop the local OCI registry fixture' \
	  '  make cases       List selectable CVE/vuln cases and their status' \
	  '  make case-info   Show one case: make case-info CASE=<id>' \
	  '  make mem-report   Show host, VM cap, and QEMU resident-memory use' \
	  '  make test        Alias for make e2e' \
	  '  make test-cli    Smoke-test every ./shirudo-lab command mapping' \
	  '  make docs-check  Validate local Markdown links, anchors, and fences' \
	  '  make lint        Shell syntax and repository checks' \
	  '  make clean       Remove container, volume, image, results (CONFIRM=1)' \
	  '  make distclean   Also remove src/ (CONFIRM=1)' \
	  '' \
	  'Variables: VM_NAME=$(VM_NAME) E2E_VM_NAME=$(E2E_VM_NAME) CASE=$(CASE)' \
	  '           VM_COUNT=$(VM_COUNT) E2E_VM_NAMES="$(E2E_VM_NAMES)" KEEP_VMS=$(KEEP_VMS)' \
	  '           REGISTRY_PORT=$(REGISTRY_PORT) REGISTRY_VM_COUNT=$(REGISTRY_VM_COUNT)' \
	  '           MEM_PER_VM_GB=$(MEM_PER_VM_GB) MEM_RESERVE_GB=$(MEM_RESERVE_GB)'

bootstrap:
	@scripts/bootstrap.sh

image: bootstrap
	@scripts/build-image.sh

up: image
	@scripts/up.sh

down:
	@scripts/down.sh

vm: up
	@scripts/vm.sh

vm-reset: up
	@scripts/vm-reset.sh

vm-list: up
	@scripts/vm-list.sh

shell: up
	@scripts/shell.sh

e2e: bootstrap image up
	@CASE="$(CASE)" E2E_VM_NAME="$(E2E_VM_NAME)" scripts/e2e.sh

e2e-multi: bootstrap image up
	@CASE="$(CASE)" VM_COUNT="$(VM_COUNT)" E2E_VM_NAMES="$(E2E_VM_NAMES)" KEEP_VMS="$(KEEP_VMS)" \
		MEM_PER_VM_GB="$(MEM_PER_VM_GB)" MEM_RESERVE_GB="$(MEM_RESERVE_GB)" scripts/e2e-multi.sh

registry-up:
	@REGISTRY_PORT="$(REGISTRY_PORT)" scripts/registry.sh start

registry-down:
	@REGISTRY_PORT="$(REGISTRY_PORT)" scripts/registry.sh stop

registry-status:
	@REGISTRY_PORT="$(REGISTRY_PORT)" scripts/registry.sh status

e2e-registry: bootstrap image up
	@REGISTRY_PORT="$(REGISTRY_PORT)" REGISTRY_VM_COUNT="$(REGISTRY_VM_COUNT)" scripts/e2e-registry.sh

e2e-registry-negative: bootstrap image up
	@REGISTRY_PORT="$(REGISTRY_PORT)" NEGATIVE_VM_NAME="$(NEGATIVE_VM_NAME)" scripts/e2e-registry-negative.sh

e2e-registry-tls: bootstrap image up
	@REGISTRY_PORT="$(REGISTRY_PORT)" REGISTRY_TLS_PORT="$(REGISTRY_TLS_PORT)" TLS_VM_NAME="$(TLS_VM_NAME)" scripts/e2e-registry-tls.sh

e2e-registry-index: bootstrap image up
	@REGISTRY_PORT="$(REGISTRY_PORT)" INDEX_VM_NAME="$(INDEX_VM_NAME)" scripts/e2e-registry-index.sh

cases:
	@scripts/cases.sh

case-info:
	@scripts/cases.sh "$(CASE)"

mem-report:
	@MEM_PER_VM_GB="$(MEM_PER_VM_GB)" MEM_RESERVE_GB="$(MEM_RESERVE_GB)" scripts/memory-report.sh

test: e2e

test-cli:
	@scripts/cli-test.sh

docs-check:
	@scripts/docs-check.sh

lint:
	@scripts/lint.sh

clean:
	@CONFIRM="$${CONFIRM:-0}" scripts/clean.sh

distclean:
	@CONFIRM="$${CONFIRM:-0}" scripts/clean.sh --all
