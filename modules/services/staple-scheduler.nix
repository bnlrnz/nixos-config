{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

let
  appName = "staple-scheduler";
  appPort = "45555";
  domain = "stalldienst.b3lo.de";
  stateDir = "/var/lib/${appName}";
  dbFile = "staple-scheduler.db";
  keepBackups = 10;

  appPkg = pkgs.buildGoModule {
    pname = appName;
    version = "0.1.0";
    src = inputs.staple-scheduler;
    vendorHash = "sha256-q23ouUNW+bJP4Jab1ow6wDbzAOQHYjasiQId8pVkcFY=";
    doCheck = false;
    postInstall = ''
      mkdir -p $out/templates
      cp -r ${inputs.staple-scheduler}/templates/* $out/templates/
    '';
  };

  # Short prefix of the package store hash, used to keep backup names unique.
  buildId = builtins.substring 0 7 (builtins.baseNameOf (toString appPkg));

  # Back up the SQLite database before a new build starts.
  # The marker file prevents a backup on plain restarts (reboots, crash
  # recovery): only a change of the built package triggers one.
  backupDatabase = pkgs.writeShellScript "${appName}-backup-db" ''
    set -euo pipefail
    export PATH="${
      lib.makeBinPath [
        pkgs.coreutils
        pkgs.findutils
        pkgs.sqlite
      ]
    }"

    db="$PWD/${dbFile}"
    marker="$PWD/.last-deployed"
    backups="$PWD/backups"

    if [ -f "$marker" ] && [ "$(cat "$marker")" = "${appPkg}" ]; then
      echo "${appName}: unchanged build, skipping database backup"
      exit 0
    fi

    if [ -f "$db" ]; then
      mkdir -p "$backups"
      stamp="$(date -u +%Y%m%dT%H%M%S%NZ)"
      target="$backups/${appName}-$stamp-${buildId}.db"

      echo "${appName}: backing up database to $target"
      sqlite3 "$db" ".backup '$target'"

      # Keep only the newest ${toString keepBackups} backups.
      find "$backups" -maxdepth 1 -type f -name '${appName}-*.db' -print \
        | sort \
        | head -n -${toString keepBackups} \
        | xargs -r rm -f
    else
      echo "${appName}: no database yet, nothing to back up"
    fi

    printf '%s\n' "${appPkg}" > "$marker"
  '';
in
{
  users.users.${appName} = {
    isSystemUser = true;
    group = appName;
  };
  users.groups.${appName} = { };

  systemd.services.${appName} = {
    preStart = ''
      rm -rf templates
      cp -r ${appPkg}/templates templates
      ${backupDatabase}
    '';
    description = "Gin web app";
    wantedBy = [ "multi-user.target" ];
    after = [ "network.target" ];
    serviceConfig = {
      User = appName;
      Group = appName;
      ExecStart = "${appPkg}/bin/staple-scheduler";
      Restart = "always";
      Type = "simple";
      Environment = "STAPLE_SCHEDULER_PORT=${appPort}";
      StateDirectory = appName;
      WorkingDirectory = stateDir;
    };
  };
  systemd.tmpfiles.rules = [
    "d ${stateDir} 0750 ${appName} ${appName} -"
  ];

  services.caddy.virtualHosts.${domain} = {
    extraConfig = ''
      reverse_proxy localhost:${builtins.toString appPort}
    '';
  };
}
