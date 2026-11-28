SHELL := /bin/bash
.DEFAULT_GOAL := help

IMAGE ?= shirudo-poc:2604
CONTAINER ?= shirudo-poc
VM_NAME ?= poc
E2E_VM_NAME ?= poc-e2e

export IMAGE CONTAINER VM_NAME E2E_VM_NAME

.PHONY: help bootstrap image up down vm vm-reset vm-list shell e2e test lint clean distclean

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
	  '  make test        Alias for make e2e' \
	  '  make lint        Shell syntax and repository checks' \
	  '  make clean       Remove container, volume, image, results (CONFIRM=1)' \
	  '  make distclean   Also remove src/ (CONFIRM=1)' \
	  '' \
	  'Variables: VM_NAME=$(VM_NAME) E2E_VM_NAME=$(E2E_VM_NAME)'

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
	@E2E_VM_NAME="$(E2E_VM_NAME)" scripts/e2e.sh

test: e2e

lint:
	@scripts/lint.sh

clean:
	@CONFIRM="$${CONFIRM:-0}" scripts/clean.sh

distclean:
	@CONFIRM="$${CONFIRM:-0}" scripts/clean.sh --all
