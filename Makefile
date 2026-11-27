HOST ?= $(shell hostname)
NIXOS_REBUILD_OPTS ?=

.PHONY: switch build test check fmt update

switch:
	sudo nixos-rebuild switch --flake .#$(HOST) $(NIXOS_REBUILD_OPTS)

build:
	nixos-rebuild build --flake .#$(HOST) $(NIXOS_REBUILD_OPTS)

test:
	sudo nixos-rebuild test --flake .#$(HOST) $(NIXOS_REBUILD_OPTS)

check:
	nix flake check

fmt:
	nix fmt

update:
	nix flake update
