#!/usr/bin/env bash
# Back up legacy nix-vps state and migrate it into Glue's /var/lib/glue state.
# Run as root on nix-vps after switching to the parallel-run Glue config:
#   sudo /home/ben/nixos-config/scripts/glue-vps-migrate.sh backup
#   sudo /home/ben/nixos-config/scripts/glue-vps-migrate.sh dry-run
#   sudo /home/ben/nixos-config/scripts/glue-vps-migrate.sh apply
# Review the dry-run reports before running apply.
set -euo pipefail

if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  echo "error: run as root (sudo)" >&2
  exit 1
fi

command -v glue >/dev/null || { echo "error: glue CLI not found on PATH; switch to the updated nixos-config first" >&2; exit 1; }

CMD=${1:-}
REPORT_ROOT=/var/lib/glue/migration-reports
mkdir -p -m 0700 "$REPORT_ROOT"

# Legacy state sources on nix-vps (read-only for migration).
BACKUP_PATHS=(
  /var/lib/spec-butler
  /var/lib/3gpp-hub
  /var/lib/3gpp-stats
  /var/www/sa3_document_manager
  /var/www/scas_browser
)

# Legacy Hub state may live directly in /var/lib/3gpp-hub or in a nested
# state/ directory (older layouts). Locate the real SCAS database rather than
# guessing from an existing empty directory.
detect_scas_hub_state() {
  local db
  db=$(find /var/lib/3gpp-hub -maxdepth 3 -type f -name scas.db -print -quit 2>/dev/null || true)
  if [[ -n "$db" ]]; then
    dirname "$(dirname "$db")"
    return
  fi
  if [[ -d /var/lib/3gpp-hub/scas ]]; then
    echo /var/lib/3gpp-hub
  elif [[ -d /var/lib/3gpp-hub/state/scas ]]; then
    echo /var/lib/3gpp-hub/state
  else
    echo /var/lib/3gpp-hub
  fi
}

detect_hub_state() {
  local candidate
  for candidate in /var/lib/3gpp-hub /var/lib/3gpp-hub/state; do
    if [[ -f "$candidate/feed.sqlite" || -f "$candidate/daily.json" ]]; then
      echo "$candidate"
      return
    fi
  done
  echo /var/lib/3gpp-hub
}

migrate_args() {
  local role=$1
  case "$role" in
    specs)
      printf '%s\n' migrate specs -c /etc/glue/specs.toml --source /var/lib/spec-butler
      ;;
    scas)
      local state db
      state=$(detect_scas_hub_state)
      db="$state/scas/scas.db"
      printf '%s\n' migrate scas -c /etc/glue/scas.toml --database "$db"
      if [[ -f "$state/scas/update.log" ]]; then
        printf '%s\n' --update-log "$state/scas/update.log"
      fi
      if [[ -d "$state/scas" ]]; then
        printf '%s\n' --archive-dir "$state/scas"
      fi
      if [[ -d "$state/ais" ]]; then
        printf '%s\n' --ais-dir "$state/ais"
      fi
      if [[ -d "$state/reports" ]]; then
        printf '%s\n' --reports-dir "$state/reports"
      fi
      ;;
    stats)
      printf '%s\n' migrate stats -c /etc/glue/stats.toml --source /var/lib/3gpp-stats
      ;;
    sa3)
      printf '%s\n' migrate sa3 -c /etc/glue/sa3.toml --source /var/www/sa3_document_manager
      ;;
    hub)
      local hub_state
      hub_state=$(detect_hub_state)
      printf '%s\n' migrate hub -c /etc/glue/hub.toml --source "$hub_state"
      ;;
    *)
      echo "unknown role $role" >&2
      exit 1
      ;;
  esac
}

run_role() {
  local mode=$1 role=$2 outdir=$3
  local -a args=()
  mapfile -t args < <(migrate_args "$role")
  if [[ $mode == dry-run ]]; then
    args+=(--dry-run)
  fi
  args+=(--json)
  local report="$outdir/$role.json"
  echo "==> glue ${args[*]}"
  glue "${args[@]}" | tee "$report"
  chmod 0600 "$report"
}

case "$CMD" in
  backup)
    stamp=$(date -u +%Y%m%dT%H%M%SZ)
    dest="/tmp/glue-vps-backup-$stamp"
    mkdir -p -m 0700 "$dest"
    for src in "${BACKUP_PATHS[@]}"; do
      [[ -e "$src" ]] || { echo "skip missing $src"; continue; }
      mkdir -p -m 0700 "$dest$(dirname "$src")"
      echo "==> rsync $src -> $dest$src"
      rsync -a --delete "$src/" "$dest$src/"
    done
    if [[ -d /home/ben/nixos-config/.git ]]; then
      git -C /home/ben/nixos-config rev-parse HEAD > "$dest/NIXOS_CONFIG_COMMIT" 2>/dev/null || true
    fi
    printf '%s\n' "$dest" > "$REPORT_ROOT/backup-path.txt"
    chmod 0600 "$REPORT_ROOT/backup-path.txt"
    echo "backup complete: $dest"
    df -h "$dest"
    ;;
  dry-run)
    [[ -s "$REPORT_ROOT/backup-path.txt" ]] || { echo "error: run 'backup' first" >&2; exit 1; }
    [[ -d "$(cat "$REPORT_ROOT/backup-path.txt")" ]] || { echo "error: backup directory is missing; rerun 'backup'" >&2; exit 1; }
    outdir="$REPORT_ROOT/dry-run-$(date -u +%Y%m%dT%H%M%SZ)"
    mkdir -p -m 0700 "$outdir"
    for role in specs scas stats sa3 hub; do
      run_role dry-run "$role" "$outdir"
    done
    printf '%s\n' "$outdir" > "$REPORT_ROOT/last-dry-run.txt"
    echo "dry-run reports: $outdir (review before apply; no target state was written)"
    ;;
  apply)
    [[ -s "$REPORT_ROOT/backup-path.txt" ]] || { echo "error: run 'backup' first" >&2; exit 1; }
    [[ -d "$(cat "$REPORT_ROOT/backup-path.txt")" ]] || { echo "error: backup directory is missing; rerun 'backup'" >&2; exit 1; }
    [[ -s "$REPORT_ROOT/last-dry-run.txt" ]] || { echo "error: run 'dry-run' and review it first" >&2; exit 1; }
    for unit in glue-hub glue-specs glue-scas glue-stats glue-sa3; do
      if systemctl is-active --quiet "$unit"; then
        echo "error: $unit is active; stop Glue roles before applying migrations" >&2
        exit 1
      fi
    done
    outdir="$REPORT_ROOT/apply-$(date -u +%Y%m%dT%H%M%SZ)"
    mkdir -p -m 0700 "$outdir"
    for role in specs scas stats sa3 hub; do
      run_role apply "$role" "$outdir"
      # Root runs the migration (legacy dirs are readable only by their
      # service users), so hand target state back to the Glue role user.
      chown -R "glue-$role:glue-$role" "/var/lib/glue/$role"
      find "/var/lib/glue/$role" -mindepth 1 ! -name operator-token -exec chmod u+rwX {} +
    done
    for role in hub specs scas sa3; do
      chmod 0400 "/var/lib/glue/$role/operator-token"
    done
    printf '%s\n' "$outdir" > "$REPORT_ROOT/last-apply.txt"
    echo "apply reports: $outdir"
    ;;
  *)
    echo "usage: $0 {backup|dry-run|apply}" >&2
    exit 2
    ;;
esac
