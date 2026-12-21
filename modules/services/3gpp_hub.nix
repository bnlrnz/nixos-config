{
  config,
  inputs,
  pkgs,
  ...
}:
let
  processor = inputs.scas-doc-processor.packages.${pkgs.stdenv.hostPlatform.system}.default;
  # pymupdf-capable interpreter for the ETSI ingest and AIS report scripts.
  processorPython = inputs.scas-doc-processor.packages.${pkgs.stdenv.hostPlatform.system}.pythonEnv;
  # 3gpp_stats is a flake input: packages.default is its runtime Python
  # environment, packages.stats is the source package (share/3gpp-stats).
  statsPython = inputs.stats.packages.${pkgs.stdenv.hostPlatform.system}.default;
in
{
  imports = [
    inputs.hub.nixosModules.default
    inputs.stats.nixosModules.default
  ];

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
        icon = "logos/spec-butler.svg";
      }
      {
        name = "SCAS Browser";
        url = "https://scas.b3lo.de";
        healthUrl = "https://scas.b3lo.de/healthz";
        statusUrl = "https://scas.b3lo.de/api/status";
        category = "SCAS";
        description = "Browse SCAS test cases and compare editions";
        icon = "logos/scas-browser.svg";
      }
      {
        name = "SA3 Document Manager";
        url = "https://sa3.b3lo.de";
        healthUrl = "https://sa3.b3lo.de/health";
        statusUrl = "https://sa3.b3lo.de/api/status";
        category = "Meetings";
        description = "Filter meeting documents and build contribution tables";
        icon = "logos/sa3-doc-manager.svg";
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
          # Code + interpreter from the stats flake (read-only store);
          # data (spreadsheets, portal cache, country DB) lives in the
          # services.3gpp-stats data plane below, NOT in the hub cache.
          statsPackage = inputs.stats.packages.${pkgs.stdenv.hostPlatform.system}.stats;
          pythonPackage = statsPython;
          dataDir = "/var/lib/3gpp-stats";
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
      etsi_ingest = "${processor}/share/scas-doc-processor/etsi_ingest.py";
      etsi_python = "${processorPython}/bin/python3";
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
        "--prefer-pdf"
        "--purge"
        # One LibreOffice conversion at a time: each soffice.bin can use
        # ~2 GB, and the default -j 4 triggered a global OOM on nix-vps.
        "-j"
        "1"
        "-o"
        "/var/lib/spec-butler/static"
      ];
      timeout = 7200;
      confirm = true;
    };

    # butler_fetch/butler_refresh run as the hub user and write into the
    # Spec Butler archive/catalog. The hub service runs with
    # ProtectSystem="full", so anything outside ReadWritePaths is read-only:
    # without these entries the downloader cannot even create its .part
    # files in /var/lib/spec-butler/static.
    extraReadWritePaths = [
      "/var/lib/spec-butler/static"
      "/var/lib/spec-butler/data"
    ];

    # Manual AIS report job (Run button, no schedule): downloads AIS N2
    # and the Verzeichnisse snapshot into state/ais/, ingests AIS into the
    # canonical SCAS DB and regenerates state/reports/latest.{md,json}
    # for the /ais-report page. Verzeichnisse is only re-downloaded when
    # missing (it defines the current review cycle's baseline).
    aisReport = {
      enable = true;
      script = "${processor}/share/scas-doc-processor/ais_report_update.py";
      python = "${processorPython}/bin/python3";
      timeout = 900;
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

  # `users.users."3gpp-hub".extraGroups` above only changes /etc/group.
  # The hub unit sets User= and Group= explicitly, in which case systemd
  # does not reliably initialize supplementary groups from /etc/group
  # (upstream systemd#33654), so grant the group explicitly here. This
  # lets the hub process traverse/write the group-writable Spec Butler
  # dirs (and read the group-readable catalog).
  systemd.services."3gpp-hub".serviceConfig.SupplementaryGroups = [ "spec-butler" ];
  systemd.services."3gpp-hub-daily".serviceConfig.SupplementaryGroups = [ "spec-butler" ];

  # Contain LibreOffice conversion memory inside the service cgroup. A huge
  # DOCX (e.g. 23.502) can make one soffice.bin grow past the host's RAM;
  # without these limits the kernel OOM-kills globally. With the limits the
  # conversion fails locally, keeps the DOCX for download, and the rest of
  # the hub keeps running.
  systemd.services."3gpp-hub".serviceConfig = {
    MemoryHigh = "2G";
    MemoryMax = "3G";
    MemorySwapMax = "1G";
  };
  systemd.services."3gpp-hub-daily".serviceConfig = {
    MemoryHigh = "2G";
    MemoryMax = "3G";
    MemorySwapMax = "1G";
  };
  systemd.services."spec-butler".serviceConfig = {
    MemoryHigh = "2G";
    MemoryMax = "3G";
    MemorySwapMax = "1G";
  };
  systemd.services."spec-butler-update".serviceConfig = {
    MemoryHigh = "2G";
    MemoryMax = "3G";
    MemorySwapMax = "1G";
  };

  # Allow the hub user (member of spec-butler) to replace the title catalog
  # and fetch new PDFs into the butler archive. Setgid (2770) so files the
  # hub creates inherit the spec-butler group and stay readable by the
  # Spec Butler service user.
  # The activation script alone is not durable: the spec-butler module's
  # tmpfiles `d` rules recreate/re-chmod these dirs to 0755/0750 at boot,
  # which would leave the group without write access again. The `z` rules
  # below re-apply group+mode after the `d` rules on every tmpfiles run
  # (z adjusts existing dirs; it wins over the upstream d rules).
  systemd.tmpfiles.rules = [
    "z /var/lib/spec-butler/data 2770 spec-butler spec-butler -"
    "z /var/lib/spec-butler/static 2770 spec-butler spec-butler -"
  ];

  system.activationScripts.specButlerDataGroupWrite = {
    deps = [ "users" ];
    text = ''
      if [ -d /var/lib/spec-butler/data ]; then
        chgrp spec-butler /var/lib/spec-butler/data
        chmod 2770 /var/lib/spec-butler/data
      fi
      if [ -d /var/lib/spec-butler/static ]; then
        chgrp spec-butler /var/lib/spec-butler/static
        chmod 2770 /var/lib/spec-butler/static
      fi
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

  # Stats data plane + periodic portal fetch (module from the 3gpp_stats
  # flake). Seed TDoc_List_Meeting_*.xlsx into dataDir once (manual copy;
  # never fetched, never committed). The fetch timer refreshes cache/ and
  # rebuilds db/3gpp.sqlite; bootstrapping an empty cache takes ~1,450
  # requests (allow up to 2h), steady-state runs are minutes. Runs as the
  # hub user so hub generation can (re)build/read the same DB.
  services."3gpp-stats" = {
    enable = true;
    user = "3gpp-hub";
    group = "3gpp-hub";
    createUser = false;
    createGroup = false;
    dataDir = "/var/lib/3gpp-stats";
    portal.environmentFile = config.sops.secrets."gppstats_portal".path;
    fetch.enable = true;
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
