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
scripts/                   secret migration helpers
Makefile                   build/switch/update helpers
legacy/                    old copy scripts, kept for reference only
```

## Secrets

Secrets are encrypted with [sops-nix](https://github.com/Mic92/sops-nix). Each host
decrypts with its SSH host key (`/etc/ssh/ssh_host_ed25519_key`); the matching age
recipient is in `.sops.yaml`.

The target layout is one file per host:

```text
secrets/nix.yaml
secrets/nix-vps.yaml
secrets/nix-pi.yaml
secrets/tp-belo.yaml
secrets/nix-test.yaml
```

`nix`, `nix-vps`, and `nix-pi` already use their per-host files. `tp-belo` and
`nix-test` still use the legacy per-service files under `secrets/<host>/` until
they are migrated.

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

For a new host, add its age recipient (derived from its SSH host key) to
`.sops.yaml`, then run the one-time recipient update on that host:

```bash
sudo ./scripts/update-secret-keys.sh
```

### Remaining tasks

Only `tp-belo` and `nix-test` still need their secret keys updated:

1. On `tp-belo` and `nix-test`, run:

   ```bash
   sudo ./scripts/update-secret-keys.sh
   ```

2. On `nix`, merge them into per-host files:

   ```bash
   SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt ./scripts/merge-host-secrets.sh
   ```

3. Point their `sops.defaultSopsFile` at `secrets/tp-belo.yaml` and
   `secrets/nix-test.yaml`, then rebuild.

The merge script skips hosts it cannot decrypt yet and refuses to overwrite
existing files, so it is safe to rerun.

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
- `staple-scheduler` (private app source, fetched over SSH)

`staple-scheduler` is private. A host that builds it needs read access to the repo
for the user *and* for the Nix daemon/root. If root cannot fetch it, pre-fetch it
once as the user and then rebuild; the source lands in the shared Nix store:

```bash
nix flake archive
sudo nixos-rebuild switch --flake .#$(hostname)
```

Update all inputs with `make switch-upgrade` or `nix flake update`.
