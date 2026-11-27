# nixos-config

Flake-based NixOS configurations for my machines.

## Hosts

| Host | System | User | Notes |
| --- | --- | --- | --- |
| `nix` | `x86_64-linux` | `ben` | Desktop, AMD GPU/AI packages, TEMIS access |
| `tp-belo` | `x86_64-linux` | `belo` | ThinkPad, desktop + TEMIS access |
| `nix-vps` | `x86_64-linux` | `ben` | Mail, n8n, OpenCloud, Immich, WireGuard |
| `nix-pi` | `aarch64-linux` | `ben` | Raspberry Pi 4, Home Assistant, AdGuard, offloads builds to `nix` |
| `nix-test` | `x86_64-linux` | `belo` | Kept for compatibility/testing |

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
Makefile                   build/switch/test/fmt helpers
legacy/                    old copy scripts, kept for reference only
```

## Rebuild

Clone the repo on the target machine, then:

```bash
git pull
make build     # build without activating
make switch    # sudo nixos-rebuild switch --flake .#$(hostname)
```

Or directly:

```bash
sudo nixos-rebuild switch --flake .#$(hostname)
```

`/etc/nixos` is no longer the source of truth. The old copy scripts in `legacy/` are retired.

`make` is installed on every host by `modules/common.nix` (and explicitly on
`nix-test`), so the Makefile works everywhere. On a host that does not have `make`
yet, activate once directly:

```bash
sudo nixos-rebuild switch --flake .#$(hostname)
```

After that, use `make switch`.

Rollback:

```bash
sudo nixos-rebuild switch --rollback
```

## Onboarding / remaining actions

- [ ] On this machine: `cd ~/nixos-config && make switch`.
- [ ] Clone the repo on every other machine.
- [ ] On each machine, run the one-time sops recipient update as root:
      `sudo ./scripts/update-secret-keys.sh`.
- [ ] Back up `~/.config/sops/age/keys.txt` offline. Never commit it.
- [ ] Run the merge from the machine with the admin key:
      `SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt ./scripts/merge-host-secrets.sh`.
      It skips hosts that are not rekeyed yet; rerun later for those.
- [ ] Verify the new `secrets/<host>.yaml` files and rebuild.
- [ ] On each machine: `make build`, then `make switch`.
- [ ] If a host cannot fetch the private `staple-scheduler` input as root, run
      `nix flake archive` as your user first, then rebuild.

## Secrets

Secrets are encrypted with [sops-nix](https://github.com/Mic92/sops-nix). Each host
decrypts with its SSH host key (`/etc/ssh/ssh_host_ed25519_key`); the matching age
recipient is in `.sops.yaml`.

A dedicated admin age key exists at `~/.config/sops/age/keys.txt` **outside this
repository**. Back it up. Its public key is:

```text
age1uq4hnzvfg2j8p980su0jzrc93f0h6qj3zp7g3mjvyjx6dtgrs35qxe0g87
```

### One-time recipient update

Existing secret files were created before the admin key was added. On each host,
run once as root:

```bash
sudo ./scripts/update-secret-keys.sh
```

This decrypts with the host key and re-encrypts with the recipients from
`.sops.yaml`, adding the admin key. Afterwards the admin key can decrypt and edit
every file.

Once the relevant hosts have run that script, merge the legacy files into one file
per host. Run it on the machine that holds the admin key (normally `nix`):

```bash
SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt ./scripts/merge-host-secrets.sh
```

The merge script writes `secrets/{nix,tp-belo,nix-vps,nix-pi,nix-test}.yaml`,
skips hosts whose legacy files cannot be decrypted yet, and refuses to overwrite
existing files. Rerun it after the remaining hosts have been rekeyed. `nix`,
`nix-vps`, and `nix-pi` already use their per-host files; `tp-belo` and `nix-test`
still use the legacy layout until they are merged.

### Editing

```bash
SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt sops secrets/<file>.yaml
```

If `sops-install-secrets` reports `0 successful groups`, the host's current SSH
host key is not a recipient of that file. Update the host key in `.sops.yaml`,
then rekey from a machine that can decrypt (the admin key or the old host key):

```bash
SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt sops updatekeys --yes secrets/<file>.yaml
```

The target layout is one file per host (`secrets/nix.yaml`, `secrets/tp-belo.yaml`,
...). Until the one-time recipient update has been run everywhere, some hosts still
use the older per-service files under `secrets/<host>/`.

## Pi external builder

`nix-pi` keeps `nix.distributedBuilds` and `nix.buildMachines` pointing at
`10.10.10.208` (the `nix` desktop) because of the Pi's limited memory. The desktop
runs the `builder` user and has `aarch64-linux` binfmt emulation enabled. Do not
remove those settings.

This is automatic once distributed builds are enabled: any build that is not
already in the local store (including the build started by `make switch`) is
scheduled to the listed builder by the local Nix daemon. There is no separate
"remote build" Makefile target. The Pi can still build locally, just much more
slowly, if the builder is unreachable. To force remote-only builds, set
`nix.settings.max-jobs = 0`; this repo does not do that by default.

NixOS 26.05 generates `/etc/nix/machines` from `nix.buildMachines` but does not set
`builders` automatically, so the Pi config also sets:

```nix
nix.settings.builders = "@/etc/nix/machines";
```

The Pi has only 1.8 GiB RAM, so the config now enables a 4 GiB `/swapfile` and
`nix.settings.max-jobs = 1`. On a Pi that does not have swap yet, create temporary
swap once before the first rebuild:

```bash
sudo fallocate -l 4G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
```

Then run `make switch`; the generated configuration makes the swap file persistent.

If the Pi's currently running Nix daemon predates the builder settings, enable the
builder temporarily for the first rebuild:

```bash
sudo cp /etc/nix/nix.conf /etc/nix/nix.conf.bak
sudo sh -c 'printf "\nbuilders = @/etc/nix/machines\ndistributed-builds = true\n" >> /etc/nix/nix.conf'
sudo systemctl restart nix-daemon
sudo nixos-rebuild switch --flake .#nix-pi --max-jobs 1
```

The new generation regenerates `/etc/nix/nix.conf` with the builder settings from
the flake, so the manual edit is only needed once. `make switch NIXOS_REBUILD_OPTS="--max-jobs 1"`
also works.

## Flake inputs

- `nixpkgs` — `nixos-26.05`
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

Update with `nix flake update` and rebuild.
