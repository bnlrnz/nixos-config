{
  config,
  inputs,
  pkgs,
  ...
}:
let
  processor = inputs.scas-doc-processor.packages.${pkgs.stdenv.hostPlatform.system}.default;
  # 3gpp_stats is a flake input: packages.default is its runtime Python
  # environment, inputs.stats itself is the (public) source tree.
  statsSrc = inputs.stats;
  statsPython = inputs.stats.packages.${pkgs.stdenv.hostPlatform.system}.default;
in
{
  imports = [ inputs.hub.nixosModules.default ];

  # The hub reads the Spec Butler title catalog, which is group-readable only.
  users.users."3gpp-hub".extraGroups = [ "spec-butler" ];

  services."3gpp-hub" = {
    enable = true;
    port = 8091;

    apps = [
      {
        name = "Spec Butler";
        url = "https://butler.b3lo.de";
        healthUrl = "http://127.0.0.1:8090/healthz";
        statusUrl = "http://127.0.0.1:8090/api/status";
        category = "Specifications";
        description = "Search the 3GPP specification PDF archive";
      }
      {
        name = "SCAS Browser";
        url = "https://scas.b3lo.de";
        healthUrl = "https://scas.b3lo.de/healthz";
        statusUrl = "https://scas.b3lo.de/api/status";
        category = "SCAS";
        description = "Browse SCAS test cases and compare editions";
      }
      {
        name = "SA3 Document Manager";
        url = "https://sa3.b3lo.de";
        healthUrl = "https://sa3.b3lo.de/health";
        statusUrl = "https://sa3.b3lo.de/api/status";
        category = "Meetings";
        description = "Filter meeting documents and build contribution tables";
      }
    ];

    inventory = {
      specArchive = "/var/lib/spec-butler/static";
      specCatalog = "/var/lib/spec-butler/data/spec_titles.json";
      specExpected = "${inputs.spec-downloader}/doc_list.txt";
      scasExpected = "${inputs.spec-downloader}/scas_list.txt";
    };

    auth = {
      operatorTokenFile = "/var/lib/3gpp-hub/operator-token";
      cookieSecure = true;
    };

    analytics = {
      enable = true;
      tools = [
        {
          name = "SA3 contributions";
          kind = "sa3_stats";
          repo = "/var/lib/3gpp-hub/analytics/3gpp_stats";
          dataDir = "/var/lib/3gpp-hub/analytics/3gpp_stats";
          outputDir = "/var/lib/3gpp-hub/analytics/3gpp_stats-output";
          python = "${statsPython}/bin/python3";
          timeout = 1800;
        }
      ];
    };

    # The SCAS pipeline needs the downloader, the doc processor, LibreOffice,
    # pandoc, and python3 for the processor's text_extr.py subprocess.
    extraPackages = [
      pkgs.pandoc
      pkgs.libreoffice
      pkgs.python3
      statsPython
    ];

    jobs.scas_update = {
      description = "Download changed SCAS documents and rebuild the SCAS database";
      type = "scas";
      schedule = "daily";
      downloader = "${inputs.spec-downloader}/spec_downloader.py";
      scas_list = "${inputs.spec-downloader}/scas_list.txt";
      processor = "${processor}/share/scas-doc-processor/zip2database.py";
      timeout = 7200;
    };

    actions.scas_update = {
      label = "Rebuild SCAS database";
      description = "Download changed SCAS documents and rebuild the canonical database";
      type = "job";
      job = "scas_update";
      confirm = true;
      timeout = 7200;
    };

    actions.butler_refresh = {
      label = "Refresh Spec Butler catalog";
      description = "Regenerate the specification title catalog from 3GPP";
      type = "command";
      command = [
        "${pkgs.python3}/bin/python3"
        "${inputs.spec-butler}/scripts/update_spec_titles.py"
        "--static"
        "/var/lib/spec-butler/static"
        "--output"
        "/var/lib/spec-butler/data/spec_titles.json"
        "--all-series"
      ];
      timeout = 1800;
      confirm = true;
    };

    actions.butler_fetch = {
      label = "Fetch Spec Butler documents";
      description = "Download the latest versions from the curated doc_list into Spec Butler";
      type = "command";
      command = [
        "${pkgs.python3}/bin/python3"
        "${inputs.spec-downloader}/spec_downloader.py"
        "-l"
        "${inputs.spec-downloader}/doc_list.txt"
        "--latest"
        "--pdf"
        "--purge"
        "-o"
        "/var/lib/spec-butler/static"
      ];
      timeout = 7200;
      confirm = true;
    };

    daily.enable = true;

    notify = {
      enable = true;
      host = "mail.b3lo.de";
      port = 465;
      ssl = true;
      starttls = false;
      username = "hub@b3lo.de";
      sender = "hub@b3lo.de";
      recipients = [ "ben@b3lo.de" ];
      passwordFile = config.sops.secrets."hub_mail_password".path;
    };
  };

  # Generate the operator token once. Read it with:
  #   sudo cat /var/lib/3gpp-hub/operator-token
  system.activationScripts.hubOperatorToken = {
    deps = [ "users" ];
    text = ''
      install -d -m 0750 -o 3gpp-hub -g 3gpp-hub /var/lib/3gpp-hub
      if [ ! -s /var/lib/3gpp-hub/operator-token ]; then
        (umask 077; ${pkgs.openssl}/bin/openssl rand -hex 32 > /var/lib/3gpp-hub/operator-token)
        chown 3gpp-hub:3gpp-hub /var/lib/3gpp-hub/operator-token
        chmod 0400 /var/lib/3gpp-hub/operator-token
      fi
    '';
  };

  # Allow the hub user (member of spec-butler) to replace the title catalog
  # and fetch new PDFs into the butler archive.
  system.activationScripts.specButlerDataGroupWrite = {
    deps = [ "users" ];
    text = ''
      if [ -d /var/lib/spec-butler/data ]; then
        chgrp spec-butler /var/lib/spec-butler/data
        chmod 0770 /var/lib/spec-butler/data
      fi
      if [ -d /var/lib/spec-butler/static ]; then
        chgrp spec-butler /var/lib/spec-butler/static
        chmod 0770 /var/lib/spec-butler/static
      fi
    '';
  };

  # Seed the analytics toolchain from the pinned stats flake input on
  # activation. cache/, db/ and the TDoc-list spreadsheets are data-plane
  # files (fetched on the host, see gpp-stats-fetch below) and are
  # excluded so activations never wipe them.
  system.activationScripts.hubAnalyticsData = {
    deps = [ "users" ];
    text = ''
      dest=/var/lib/3gpp-hub/analytics/3gpp_stats
      install -d -m 0750 -o 3gpp-hub -g 3gpp-hub /var/lib/3gpp-hub/analytics
      ${pkgs.rsync}/bin/rsync -a --delete \
        --exclude=/cache/ --exclude=/db/ --exclude='/*.xlsx' --exclude=/.git/ \
        ${statsSrc}/ $dest/
      install -d -m 0750 -o 3gpp-hub -g 3gpp-hub /var/lib/3gpp-hub/analytics/3gpp_stats-output
      # One-time migration: seed data-plane files from the legacy
      # hand-synced checkout where they are still missing in $dest.
      legacy=/home/ben/analytics-src/3gpp_stats
      if [ -d $legacy ]; then
        ${pkgs.rsync}/bin/rsync -a --ignore-existing $legacy/*.xlsx $dest/ || true
        [ -d $legacy/cache ] && ${pkgs.rsync}/bin/rsync -a --ignore-existing $legacy/cache/ $dest/cache/ || true
        [ -d $legacy/db ] && ${pkgs.rsync}/bin/rsync -a --ignore-existing $legacy/db/ $dest/db/ || true
      fi
      chown -R 3gpp-hub:3gpp-hub /var/lib/3gpp-hub/analytics
    '';
  };

  # 3GPP portal credentials for the stats cache fetch, as env-style lines
  # (GPPSTATS_USER=… / GPPSTATS_PASSWORD=…). Add/replace the value with:
  #   sops set secrets/nix-vps.yaml '["gppstats_portal"]' '"GPPSTATS_USER=…\nGPPSTATS_PASSWORD=…\n"'
  sops.secrets."gppstats_portal" = {
    owner = "3gpp-hub";
    group = "3gpp-hub";
    mode = "0400";
  };

  # Incremental portal fetch + DB rebuild. Bootstrapping an empty cache
  # takes ~1,450 requests (allow up to 2h); steady-state runs are minutes.
  systemd.services.gpp-stats-fetch = {
    description = "Fetch 3GPP portal attendance snapshots and rebuild the stats DB";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    serviceConfig = {
      Type = "oneshot";
      User = "3gpp-hub";
      Group = "3gpp-hub";
      WorkingDirectory = "/var/lib/3gpp-hub/analytics/3gpp_stats";
      EnvironmentFile = config.sops.secrets."gppstats_portal".path;
      TimeoutStartSec = "2h";
      ExecStart = "${pkgs.bash}/bin/bash -c '${statsPython}/bin/python3 -m gpp_stats fetch meetings --raw cache --end \"$(date +%F)\" && ${statsPython}/bin/python3 -m gpp_stats fetch participants --raw cache && ${statsPython}/bin/python3 -m gpp_stats ingest --raw cache --db db/3gpp.sqlite'";
    };
  };

  systemd.timers.gpp-stats-fetch = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "weekly";
      RandomizedDelaySec = "1h";
      Persistent = true;
      Unit = "gpp-stats-fetch.service";
    };
  };

  services.caddy.virtualHosts."hub.b3lo.de".extraConfig = ''
    header / {
      Strict-Transport-Security "max-age=31536000; includeSubDomains"
        X-XSS-Protection "1; mode=block"
        Referrer-Policy "strict-origin-when-cross-origin"
        Permissions-Policy "camera=(), microphone=(), geolocation=()"
        X-Content-Type-Options "nosniff"
        X-Frame-Options "DENY"
    }
    basic_auth {
      butler $2a$14$NUtA09hKyUAQQRgLwEd7werlrqB4jL/bwPAkco7YZGVI66uts0zkq
    }
    reverse_proxy http://127.0.0.1:8091
  '';
}
