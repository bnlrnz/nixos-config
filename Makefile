HOST ?= $(shell hostname)
NIXOS_REBUILD_OPTS ?=

.PHONY: switch switch-upgrade build test check fmt update clean gc

switch:
	sudo nixos-rebuild switch --flake .#$(HOST) $(NIXOS_REBUILD_OPTS) -L

switch-upgrade:
	nix flake update
	sudo nixos-rebuild switch --flake .#$(HOST) $(NIXOS_REBUILD_OPTS) -L

build:
	nixos-rebuild build --flake .#$(HOST) $(NIXOS_REBUILD_OPTS) -L

test:
	sudo nixos-rebuild test --flake .#$(HOST) $(NIXOS_REBUILD_OPTS) -L

check:
	nix flake check

fmt:
	nix fmt

update:
	nix flake update --commit-lock-file

clean:
	rm -f result result-*

gc:
	sudo nix-collect-garbage -d
