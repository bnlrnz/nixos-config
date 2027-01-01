# Glue migration / cutover on `nix-vps`

Status: **cutover executed on `nix-vps`** (commit `8e7e51e`, then
`parallelRun = false`). The legacy Python service modules
(`spec_butler.nix`, `3gpp_hub.nix`, `sa3_document_manager.nix`) and their
flake inputs (`spec-butler`, `scas_browser`, `scas-doc-processor`,
`sa3-document-manager`, `hub`, `stats`) were removed on 2026-12-31. The legacy
state directories and the backup remain in place for rollback/inspection. The
procedure below is retained as the historical runbook and rollback reference.

Rollback baseline for the old setup:

- NixOS config commit: `48da2d7` (tag `old-setup-pre-glue-vps-48da2d7`)
- Glue code rollback baseline: `d18b682` (tag
  `old-setup-pre-migration-d18b682` in `3gpp_glue`)
- Local workstation backup of legacy data:
  `/tmp/opencode/pre-migration-backup-20261226-103147/`

## What was changed in nixos-config

- Added flake input `glue` pinned to `3gpp_glue` commit `4add3e4`
  (`flake.lock` updated).
- Added `modules/services/glue.nix`:
  - Glue state: `/var/lib/glue/<role>`, runtime: `/run/glue`
  - separate loopback listeners: Hub `18091`, Specs `18092`, SCAS `18093`,
    SA3 `18094` (Stats is internal-only)
  - `parallelRun = true`: roles are configured/installed but **not auto-started**
    during the parallel-run stage; Hub daily/notify, Stats fetch and Specs sync
    timers are disabled during this phase.
  - Per-role operator tokens generated under `/var/lib/glue/<role>/operator-token`
    (0400, owned by the Glue role user).
  - New sops secrets with the same values as the legacy ones:
    `glue_hub_mail_password` (owner `glue-hub`) and `glue_gppstats_portal`
    (owner `glue-stats`).
  - Cutover Caddy vhosts are already defined behind `parallelRun = false`.
- Added `scripts/glue-vps-migrate.sh` for backup, dry-run and apply on the VPS.
- Added `glue` to `environment.systemPackages` on `nix-vps`.

Legacy modules `spec_butler.nix`, `3gpp_hub.nix` and
`sa3_document_manager.nix` were imported during Phase 1 and have since been
removed at cutover (their flake inputs are gone too; only the
`spec-downloader` input remains because the Glue Specs role uses it via
`SPEC_DOWNLOADER`).

No legacy Mirko service or data existed on `nix-vps`, so nothing was migrated
for Mirko. A fresh `meetingsSupervisor` role is enabled for new sessions
(internal peer auto-wired into the Hub; public gateway at `mirko.b3lo.de`
once DNS points there); `glue migrate meetings` is available if a portable
Mirko folder needs to be imported later.

## Phase 1 — deploy parallel-run configs, back up, migrate, smoke test

Run these on `nix-vps` as user `ben` / with `sudo` where shown.

1. Update the repo and switch to the prepared parallel-run config:

   ```bash
   cd ~/nixos-config
   git pull --ff-only
   sudo nixos-rebuild switch --flake .#nix-vps
   ```

   This installs `/etc/glue/{hub,specs,scas,stats,sa3}.toml` and the Glue
   systemd units without starting the Glue roles yet. Legacy services and
   Caddy must remain active.

   Check:

   ```bash
   systemctl is-active spec-butler scas_browser sa3_document_manager 3gpp-hub
   systemctl is-active glue-hub glue-specs glue-scas glue-stats glue-sa3 || true
   command -v glue
   sudo ls -l /etc/glue /var/lib/glue/*/operator-token
   ```

   Expected: legacy services `active`, Glue `inactive`, `glue` on PATH.

2. Back up all legacy state under `/tmp` before migrating:

   ```bash
   sudo /home/ben/nixos-config/scripts/glue-vps-migrate.sh backup
   ```

   The script copies `/var/lib/spec-butler`, `/var/lib/3gpp-hub`,
   `/var/lib/3gpp-stats`, `/var/www/sa3_document_manager` and
   `/var/www/scas_browser` into `/tmp/glue-vps-backup-<UTC timestamp>/` and
   records the path in `/var/lib/glue/migration-reports/backup-path.txt`.
   Verify `df -h` shows enough free space on `/` for the backup.

3. Run dry-runs and review reports before applying:

   ```bash
   sudo /home/ben/nixos-config/scripts/glue-vps-migrate.sh dry-run
   sudo ls -l /var/lib/glue/migration-reports/dry-run-*/
   ```

   The script auto-detects whether legacy Hub state is directly under
   `/var/lib/3gpp-hub` or nested under `/var/lib/3gpp-hub/state` by locating
   the real `scas.db` (and passes explicit `--database`/`--update-log`/
   archive/AIS/reports paths to `glue migrate scas`).

   Expected from the current nix-vps state:
   - Specs: archive PDFs from `/var/lib/spec-butler/static` and catalog entries
     from `data/spec_titles.json` (catalog count was 3814 locally; production
     archive may have many PDFs).
   - SCAS: `scas.db` counts match the located legacy `scas.db`; `update.log`,
     ZIPs, `ais/`, `reports/` present if legacy state has them.
   - Stats: meetings/persons/orgs/attendance counts match
     `/var/lib/3gpp-stats/db/3gpp.sqlite`, snapshots/workbooks/artifacts
     planned.
   - SA3: `meeting_index_*.xlsx` count (13 files visible under
     `/var/www/sa3_document_manager`).
   - Hub: feed/daily migrated from `/var/lib/3gpp-hub`; a warning about missing
     `feed.sqlite`/`daily.json` is expected only if legacy Hub has none.
   - Dry-run writes zero files under `/var/lib/glue/{hub,specs,scas,stats,sa3}`.
     Stop here and inspect unexpected conflicts/warnings before applying.

4. Apply the migration:

   ```bash
   sudo /home/ben/nixos-config/scripts/glue-vps-migrate.sh apply
   ```

   Check all roles reported `Copied`/`ok` and reports are under
   `/var/lib/glue/migration-reports/apply-*/`. Because `sudo` runs the
   migration as root, the script hands each `/var/lib/glue/<role>` tree back to
   `glue-<role>:glue-<role>` and keeps the operator tokens at `0400`.

5. Start the migrated Glue roles explicitly and run smoke checks:

   ```bash
   sudo systemctl start glue-specs glue-scas glue-stats glue-sa3 glue-hub
   systemctl status --no-pager glue-specs glue-scas glue-stats glue-sa3 glue-hub
   ```

   Loopback checks (old services are still serving public domains):

   ```bash
   curl -fsS http://127.0.0.1:18092/healthz
   curl -fsS http://127.0.0.1:18092/api/status | jq .
   curl -fsS http://127.0.0.1:18093/healthz
   curl -fsS http://127.0.0.1:18093/api/status | jq .
   curl -fsS http://127.0.0.1:18094/api/status | jq .
   curl -fsS http://127.0.0.1:18091/healthz
   sudo curl --silent --show-error --unix-socket /run/glue/stats/internal.sock \
     http://localhost/internal/v1/stats/status | jq .
   ```

   Compare counts/content against the still-running legacy services
   (`http://127.0.0.1:8090/api/status`, `http://127.0.0.1:8091/...`, SA3/SCAS
   loopback/Unix sockets) and check Glue logs:

   ```bash
   journalctl -u 'glue-*' -n 100 --no-pager
   ```

   Operator tokens are readable by root only:

   ```bash
   sudo cat /var/lib/glue/hub/operator-token
   sudo cat /var/lib/glue/specs/operator-token
   sudo cat /var/lib/glue/scas/operator-token
   sudo cat /var/lib/glue/sa3/operator-token
   ```

   Do not proceed to cutover until counts/pages/operations match and no
   unexpected defects remain.

## Phase 2 — cut over public traffic to Glue

Only after Phase 1 smoke checks pass:

1. In `modules/services/glue.nix`, set `parallelRun = false;`. This enables
   automatic startup of Glue roles, Hub daily/notify, Stats fetch and the Glue
   Caddy vhosts (on ports `18091..18094`).
2. In `hosts/nix-vps/default.nix`, remove these legacy imports:
   - `../../modules/services/sa3_document_manager.nix`
   - `../../modules/services/spec_butler.nix`
   - `../../modules/services/3gpp_hub.nix`
3. Validate and switch:

   ```bash
   cd ~/nixos-config
   nix flake check
   sudo nixos-rebuild switch --flake .#nix-vps
   ```

4. Verify:
   - old units are gone/inactive: `spec-butler`, `scas_browser`,
     `sa3_document_manager`, `3gpp-hub`, `3gpp-hub-daily`, `3gpp-stats-fetch`
   - Glue units are active; `glue-hub-daily.timer` and `glue-stats-fetch.timer`
     are scheduled
   - public `https://butler.b3lo.de/healthz`, `https://hub.b3lo.de/healthz`,
     `https://scas.b3lo.de/healthz`, `https://sa3.b3lo.de/health` respond
   - log in with the Glue operator token (the outer Caddy basic-auth remains
     on `butler`/`hub`; `scas`/`sa3` now require the Glue operator login)
   - run one small Hub action/job and check `journalctl -u glue-hub` plus mail
     digest path when appropriate.
5. Keep legacy state directories and the `/tmp/glue-vps-backup-*` backup
   untouched through final acceptance. Archive old repositories/state only
   after the acceptance gate is signed off.

## Rollback

### Before Phase 2 (parallel-run stage)

Legacy services were never stopped and legacy state was not modified. Stop the
Glue roles and remove/keep aside `/var/lib/glue` if desired:

```bash
sudo systemctl stop glue-hub glue-specs glue-scas glue-stats glue-sa3
```

To return the NixOS config itself to the pre-Glue old setup commit:

```bash
cd ~/nixos-config
git switch -c rollback-old-setup 48da2d7
sudo nixos-rebuild switch --flake .#nix-vps
```

### After Phase 2 (cutover)

1. Switch nixos-config back to the old setup commit/tag:

   ```bash
   cd ~/nixos-config
   git switch -c rollback-old-setup 48da2d7
   sudo nixos-rebuild switch --flake .#nix-vps
   ```

   This reinstalls/starts the legacy services and Caddy vhosts. The legacy
   state directories were never changed by migration, so normally this is
   enough.
2. If any legacy state must be restored from the VPS backup (path recorded in
   `/var/lib/glue/migration-reports/backup-path.txt`):

   ```bash
   sudo rsync -a --delete /tmp/glue-vps-backup-<timestamp>/var/lib/spec-butler/ /var/lib/spec-butler/
   sudo rsync -a --delete /tmp/glue-vps-backup-<timestamp>/var/lib/3gpp-hub/ /var/lib/3gpp-hub/
   sudo rsync -a --delete /tmp/glue-vps-backup-<timestamp>/var/lib/3gpp-stats/ /var/lib/3gpp-stats/
   sudo rsync -a --delete /tmp/glue-vps-backup-<timestamp>/var/www/sa3_document_manager/ /var/www/sa3_document_manager/
   sudo rsync -a --delete /tmp/glue-vps-backup-<timestamp>/var/www/scas_browser/ /var/www/scas_browser/
   ```

3. Glue state stays under `/var/lib/glue` for recovery/inspection; legacy and
   Glue state are not synchronized after migration.

For the local workstation migration rollback, see
`~/Workspace/3gpp_glue/docs/MIGRATION_NEXT_STEPS.md` section 0 and the Glue
commit/tag `d18b682` / `old-setup-pre-migration-d18b682`.
