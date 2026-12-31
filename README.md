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
`flake.lock` in your working tree; commit the result if you want to keep the new
pins. Prefer `make update` when you want the bump recorded as its own commit.

Other targets:

```bash
make build     # build without activating
make test      # activate temporarily
make check     # nix flake check
make fmt       # format Nix files
make update    # update flake.lock and commit it
make clean     # remove local result symlinks
make gc        # delete old generations and garbage-collect the Nix store
```

`make gc` is destructive: it removes old system generations, so older rollback
targets are no longer available.

The `nix-vps` Glue cutover history and rollback procedure are in
[GLUE_MIGRATION.md](GLUE_MIGRATION.md).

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
Makefile                   build/switch/update helpers
legacy/                    old copy scripts, kept for reference only
```

## Secrets

Secrets are encrypted with [sops-nix](https://github.com/Mic92/sops-nix).

Each host has one file, referenced by `sops.defaultSopsFile`:

```text
secrets/nix.yaml
secrets/nix-vps.yaml
secrets/nix-pi.yaml
secrets/tp-belo.yaml
secrets/throwaway.yaml
secrets/nix-test.yaml
```

### Host keys

`nix`, `nix-vps`, `nix-pi`, and `nix-test` use a post-quantum hybrid age
identity (ML-KEM-768 + X25519) at `/var/lib/sops-nix/pq-age-key.txt`. Their
host config contains:

```nix
sops.age.keyFile = "/var/lib/sops-nix/pq-age-key.txt";
sops.age.sshKeyPaths = lib.mkForce [ ];
```

`tp-belo` and `throwaway` still decrypt with their SSH host key
(`/etc/ssh/ssh_host_ed25519_key`) until they are migrated; their files still
list classical recipients in `.sops.yaml`.

sops-nix installs secrets from the activation script by default. There is no
`sops-nix.service` to check; a successful `nixos-rebuild switch` and a fresh
`/run/secrets` are the signal that decryption worked.

### Admin key

The admin age key lives at `~/.config/sops/age/keys.txt` on `nix`, outside this
repository. It contains both the classical identity and the post-quantum
identity (`&admin-pq` in `.sops.yaml`). Back it up.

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

1. On the host, generate a post-quantum identity as root:

   ```bash
   sudo age-keygen -pq -o /var/lib/sops-nix/pq-age-key.txt
   sudo chmod 400 /var/lib/sops-nix/pq-age-key.txt
   sudo age-keygen -y /var/lib/sops-nix/pq-age-key.txt
   ```

2. Add the printed `age1pq…` recipient and a creation rule for
   `secrets/<host>.yaml` to `.sops.yaml`.

3. On `nix`, create and encrypt the host file with the admin key:

   ```bash
   SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt sops secrets/<host>.yaml
   ```

4. Point the host config at it:

   ```nix
   sops.defaultSopsFile = ../../secrets/<host>.yaml;
   sops.age.keyFile = "/var/lib/sops-nix/pq-age-key.txt";
   sops.age.sshKeyPaths = lib.mkForce [ ];
   ```

### Rotation

`sops updatekeys` only re-wraps the existing data key. Use `sops rotate -i` to
replace a file's data key, and change the actual long-lived secrets after a
recipient migration: old encrypted values remain in git history.

### Troubleshooting

If `sops-install-secrets` reports `0 successful groups`, the host's key is not
a recipient of the file. Check that the host's `age1pq…` key is in the matching
`.sops.yaml` rule, then run `sops updatekeys --yes secrets/<host>.yaml` from
`nix`.

## Mail backup (nix-vps)

The mailspool (`/var/vmail`) is backed up nightly (02:34 Europe/Berlin,
`mail-to-opencloud-backup.timer`) with restic by
`modules/services/mailserver.nix`. The repository lives inside the
OpenCloud user storage on the same host:

```text
/var/lib/opencloud/storage/users/users/aeb91904-01ed-4b87-84e9-8a88a161fee5/Sonstiges/MailBackup.restic
```

In the web UI that is **Files → Sonstiges → MailBackup.restic**: encrypted
chunks (`config`, `data/`, `index/`, `keys/`, `snapshots/`), not browsable
mail. Retention: last 14 daily snapshots (`restic forget --keep-daily 14
--prune` runs after each backup). Note this protects against
deletion/corruption on the host, not host loss — for real durability point
the repository at an off-host target.

The repository password is the sops secret `mail_backup/restic_password`
in `secrets/nix-vps.yaml` (runtime path:
`/run/secrets/mail_backup/restic_password`). Losing it means the backup is
unrecoverable; it is also recoverable from the admin age key via sops.

Verify and restore (on nix-vps, as root):

```bash
export RESTIC_REPOSITORY=/var/lib/opencloud/storage/users/users/aeb91904-01ed-4b87-84e9-8a88a161fee5/Sonstiges/MailBackup.restic
export RESTIC_PASSWORD_FILE=/run/secrets/mail_backup/restic_password

restic snapshots                       # verify a backup exists
restic restore <snapshot-id> --target /var/restore-mail
```

## Flake inputs

- `nixpkgs` — `nixos-26.11`
- `nixpkgs-unstable` — exposed as `pkgs.unstable`
- `sops-nix`
- `nixos-mailserver`
- `nixos-hardware` (Pi 4)
- `staple-scheduler` (app source, pinned to a GitHub branch)
- `glue` (multi-role 3GPP Glue service stack)
- `spec-downloader` (legacy downloader script used by Glue Specs fetch/sync)

`staple-scheduler` is fetched from GitHub over HTTPS, so a normal rebuild can
fetch it without extra credentials.

Update all inputs with `make switch-upgrade` or `nix flake update`.

### Keeping `flake.lock` sane

`flake.lock` is committed on purpose: it is the single resolved snapshot shared
by every host. Do not make it machine-specific and do not drop it from git,
otherwise each checkout re-resolves inputs and hosts drift apart.

To avoid merge conflicts, only update the lock in one place (e.g. on `nix` or
another designated host) and let everyone else run `make switch` with the
committed pin. `make update` records the bump as an isolated commit:

```bash
make update    # nix flake update --commit-lock-file
```

To bump a single input instead: `nix flake update <input> --commit-lock-file`.

If a lock conflict happens anyway, never hand-merge the JSON. Take one side
wholesale and regenerate a coherent lock:

```bash
git checkout --ours flake.lock   # or --theirs; either is fine
nix flake update
git add flake.lock && git commit # or: git rebase --continue
```
