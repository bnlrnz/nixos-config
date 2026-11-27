HOST ?= $(shell hostname)

.PHONY: switch build test check fmt update

switch:
	sudo nixos-rebuild switch --flake .#$(HOST)

build:
	nixos-rebuild build --flake .#$(HOST)

test:
	sudo nixos-rebuild test --flake .#$(HOST)

check:
	nix flake check

fmt:
	nix fmt

update:
	nix flake update
