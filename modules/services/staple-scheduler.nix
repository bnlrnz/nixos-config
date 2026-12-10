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

  appPkg = inputs.staple-scheduler.packages.${pkgs.stdenv.hostPlatform.system}.default;

  # Short prefix of the package store hash, used to keep backup names unique.
  buildId = builtins.substring 0 7 (builtins.baseNameOf (toString appPkg));

  # The app runs as an unprivileged user, but the state directory may contain
  # files created by root (for example from the pre-NixOS deployment). Fix
  # ownership before the service's preStart touches the directory.
  prepareState = pkgs.writeShellScript "${appName}-prepare-state" ''
    set -eu
    export PATH="${lib.makeBinPath [ pkgs.coreutils ]}"

    mkdir -p ${stateDir}

    # Secrets are generated once and kept out of the Nix store. The admin
    # password is the second line of ${stateDir}/env.
    if [ ! -f ${stateDir}/env ]; then
      umask 077
      printf 'STAPLE_SCHEDULER_JWT_SECRET=%s\nSTAPLE_SCHEDULER_ADMIN_PASSWORD=%s\n' \
        "$(head -c 32 /dev/urandom | base64 | tr -d '\n')" \
        "$(head -c 18 /dev/urandom | base64 | tr -d '\n/+=')" \
        > ${stateDir}/env
    fi

    chown -R ${appName}:${appName} ${stateDir}
    chmod -R u+rwX ${stateDir}
    chmod 600 ${stateDir}/env
  '';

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

  systemd.services."${appName}-prepare" = {
    description = "Make the ${appName} state directory writable";
    before = [ "${appName}.service" ];
    requiredBy = [ "${appName}.service" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = prepareState;
    };
  };

  systemd.services.${appName} = {
    preStart = ''
      rm -rf templates static
      cp -r ${appPkg}/templates templates
      if [ -d ${appPkg}/static ]; then
        cp -r ${appPkg}/static static
      fi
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
      EnvironmentFile = "${stateDir}/env";
      StateDirectory = appName;
      WorkingDirectory = stateDir;

      # preStart copies templates/static into the state dir, so it stays
      # writable via StateDirectory; everything else is read-only.
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      RestrictAddressFamilies = [
        "AF_UNIX"
        "AF_INET"
        "AF_INET6"
      ];
    };
  };
  systemd.tmpfiles.rules = [
    "d ${stateDir} 0750 ${appName} ${appName} -"
  ];

  services.caddy.virtualHosts.${domain} = {
    extraConfig = ''
      header / {
        Strict-Transport-Security "max-age=31536000; includeSubDomains"
        X-Content-Type-Options "nosniff"
        X-Frame-Options "SAMEORIGIN"
        Referrer-Policy "strict-origin-when-cross-origin"
        Permissions-Policy "camera=(), microphone=(), geolocation=()"
      }
      reverse_proxy localhost:${builtins.toString appPort}
    '';
  };
}
