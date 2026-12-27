HOST ?= $(shell hostname)
REMOTE_HOST ?= ben@nix-vps
NIXOS_REBUILD_OPTS ?=

.PHONY: switch switch-remote switch-upgrade build test check fmt update update-private clean gc

switch:
	sudo nixos-rebuild switch --flake .#$(HOST) $(NIXOS_REBUILD_OPTS) -L

switch-remote:
	sudo nixos-rebuild switch --flake .#$(HOST) \
	  --target-host $(REMOTE_HOST) \
	  --build-host localhost \
	  --use-remote-sudo $(NIXOS_REBUILD_OPTS) -L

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

# Update only the github:bnlrnz/* inputs (e.g. staple-scheduler, hub, stats),
# leaving nixpkgs/nixpkgs-unstable and other public inputs untouched.
# Inputs are extracted from flake.nix so new private inputs are picked up
# automatically.
update-private:
	@inputs=$$(grep -oP '^\s*\K[\w-]+(?=\.url\s*=\s*"github:bnlrnz/)' flake.nix); \
	test -n "$$inputs" || { echo "update-private: no github:bnlrnz inputs found in flake.nix" >&2; exit 1; }; \
	echo "update-private: updating: $$inputs"; \
	nix flake update --commit-lock-file $$inputs

clean:
	rm -f result result-*

gc:
	sudo nix-collect-garbage -d
