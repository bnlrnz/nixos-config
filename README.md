# nixos-config

Flake-based NixOS configurations for my machines.

## Usage

From the repo root on the target machine:

```bash
git pull

# Build and activate using the currently locked inputs
make switch
# or
sudo nixos-rebuild switch --flake .#$(hostname)

# Update flake inputs, then build and activate
make switch-upgrade
# or
nix flake update
sudo nixos-rebuild switch --flake .#$(hostname)
```

`nixos-rebuild --upgrade` is channel-based and has no effect with `--flake` in
NixOS 26.11, so `make switch-upgrade` runs `nix flake update` instead. It updates
`flake.lock`; commit the result if you want to keep the new pins.

Other targets:

```bash
make build     # build without activating
make test      # activate temporarily
make check     # nix flake check
make fmt       # format Nix files
make update    # only update flake.lock
make clean     # remove local result symlinks
make gc        # delete old generations and garbage-collect the Nix store
```

`make gc` is destructive: it removes old system generations, so older rollback
targets are no longer available.

Rollback:

```bash
sudo nixos-rebuild switch --rollback
```

`/etc/nixos` is no longer the source of truth. The old copy scripts in `legacy/`
are retired.

If a host does not have `make` yet, activate once directly:

```bash
sudo nixos-rebuild switch --flake .#$(hostname)
```

## Hosts

| Host | System | User | Notes |
| --- | --- | --- | --- |
| `nix` | `x86_64-linux` | `ben` | Desktop, AMD GPU/AI packages, TEMIS access |
| `tp-belo` | `x86_64-linux` | `belo` | ThinkPad, desktop + TEMIS access |
| `throwaway` | `x86_64-linux` | `belo` | ThinkPad clone of `tp-belo`, separate hardware |
| `nix-vps` | `x86_64-linux` | `ben` | Mail, n8n, OpenCloud, Immich, WireGuard |
| `nix-pi` | `aarch64-linux` | `ben` | Raspberry Pi 4, Home Assistant, AdGuard; builds are offloaded to `nix` |
| `nix-test` | `x86_64-linux` | `belo` | Kept for compatibility/testing |

The Pi's remote-builder settings live in `hosts/nix-pi/default.nix`. It currently
uses the mainline 6.18 kernel because the 26.11 `linux-rpi` vendor kernel does not
build (missing `tools_128bit_types` patch in nixpkgs 26.11).

## Layout

```text
flake.nix                  inputs and nixosConfigurations
hosts/<host>/default.nix   host-specific settings
hosts/<host>/hardware-configuration.nix
modules/                   shared NixOS modules
modules/services/          service modules (mail, n8n, WireGuard, ...)
modules/packages/          package lists
secrets/                   sops-encrypted YAML
.sops.yaml                 sops recipients and creation rules
scripts/                   one-time secret migration helpers
Makefile                   build/switch/update helpers
legacy/                    old copy scripts, kept for reference only
```

## Secrets

Secrets are encrypted with [sops-nix](https://github.com/Mic92/sops-nix). Each host
decrypts with its SSH host key (`/etc/ssh/ssh_host_ed25519_key`); the matching age
recipient is in `.sops.yaml`.

Each host has one file, referenced by `sops.defaultSopsFile`:

```text
secrets/nix.yaml
secrets/nix-vps.yaml
secrets/nix-pi.yaml
secrets/tp-belo.yaml
secrets/throwaway.yaml
secrets/nix-test.yaml
```

The older per-service files under `secrets/<host>/` are no longer read. They can
be deleted, together with their creation rules in `.sops.yaml`, once they are no
longer needed for reference.

### Admin key

A dedicated admin age key exists at `~/.config/sops/age/keys.txt` on `nix`,
**outside this repository**. Back it up. Its public key is:

```text
age1uq4hnzvfg2j8p980su0jzrc93f0h6qj3zp7g3mjvyjx6dtgrs35qxe0g87
```

The admin key is a recipient of every per-host file, so it can decrypt and edit
them from `nix`. It is not present on the other hosts.

### Adding or editing secrets

Edit the host file with the admin key:

```bash
SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt sops secrets/<host>.yaml
```

Then declare the secret in the host or module:

```nix
sops.secrets."service/name" = { };
```

If the secret is in the host's `sops.defaultSopsFile`, no path is needed;
otherwise set `sopsFile = ../../secrets/<host>.yaml;`.

### New host

1. Derive the host's age recipient from its SSH host key:

   ```bash
   ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub
   ```

2. Add that recipient and a creation rule for `secrets/<host>.yaml` to
   `.sops.yaml`.

3. On `nix`, create and encrypt the host file with the admin key:

   ```bash
   SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt sops secrets/<host>.yaml
   ```

4. Point the host config at it:

   ```nix
   sops.defaultSopsFile = ../../secrets/<host>.yaml;
   ```

The scripts in `scripts/` are one-time helpers for the old per-service layout.
They remain safe to rerun: `update-secret-keys.sh` adds the admin recipient to
every file a host can already decrypt, and `merge-host-secrets.sh` merges those
files into `secrets/<host>.yaml` without overwriting existing files.

### Troubleshooting

If `sops-install-secrets` reports `0 successful groups`, the host's current SSH
host key is not a recipient of that file. Update the host key in `.sops.yaml`,
then rekey from a machine that can decrypt:

```bash
SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt sops updatekeys --yes secrets/<file>.yaml
```

## Flake inputs

- `nixpkgs` — `nixos-26.11`
- `nixpkgs-unstable` — exposed as `pkgs.unstable`
- `sops-nix`
- `nixos-mailserver`
- `nixos-hardware` (Pi 4)
- `staple-scheduler` (app source, pinned to a GitHub branch)

`staple-scheduler` is fetched from GitHub over HTTPS, so a normal rebuild can
fetch it without extra credentials.

Update all inputs with `make switch-upgrade` or `nix flake update`.
