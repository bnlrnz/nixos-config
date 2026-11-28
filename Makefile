HOST ?= $(shell hostname)
NIXOS_REBUILD_OPTS ?=

.PHONY: switch switch-upgrade build test check fmt update clean gc

switch:
	sudo nixos-rebuild switch --flake .#$(HOST) $(NIXOS_REBUILD_OPTS)

switch-upgrade:
	nix flake update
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

clean:
	rm -f result result-*

gc:
	sudo nix-collect-garbage -d
