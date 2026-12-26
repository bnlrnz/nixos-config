# Glue multi-role replacement for the legacy Spec Butler, SCAS Browser, SA3
# Document Manager, 3GPP Stats and Hub services on nix-vps.
#
# Phase 1 (parallel-run): Glue uses separate state/runtime paths and loopback
# ports 18091..18094 while the legacy services stay enabled and Caddy keeps
# routing the public domains to them. The role units are deliberately not
# auto-started until the legacy state has been backed up/migrated and the
# migrated roles have been smoke-tested.
#
# Phase 2 (cutover): flip `parallelRun = false`, remove the legacy service
# imports, rebuild/switch (this enables the Caddy vhosts and Glue timers). The
# dedicated Glue mail/stats sops secrets are already owned by the Glue role
# users. See GLUE_MIGRATION.md in this repository.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  parallelRun = false;

  roleToken = role: "/var/lib/glue/${role}/operator-token";
  authRoles = [
    "hub"
    "specs"
    "scas"
    "sa3"
  ];
in
{
  imports = [ inputs.glue.nixosModules.default ];

  # Make the `glue` CLI available for dry-runs, migration and operator checks.
  environment.systemPackages = [ config.services.glue.package ];

  services.glue = {
    enable = true;
    stateDir = "/var/lib/glue";
    runtimeDir = "/run/glue";

    hub = {
      enable = true;
      auth.operatorTokenFile = roleToken "hub";
      publicListener = "127.0.0.1:18091";
      scasPublicUrl = "https://scas.b3lo.de";

      peers = {
        specs = "/run/glue/specs/internal.sock";
        scas = "/run/glue/scas/internal.sock";
        stats = "/run/glue/stats/internal.sock";
        sa3 = "/run/glue/sa3/internal.sock";
      };

      apps = [
        {
          name = "Spec Butler";
          url = "https://butler.b3lo.de";
          description = "Search the 3GPP specification PDF archive";
          category = "Specifications";
          icon = "logos/spec-butler.svg";
          healthUrl = "https://butler.b3lo.de/healthz";
          statusUrl = "https://butler.b3lo.de/api/status";
        }
        {
          name = "SCAS Browser";
          url = "https://scas.b3lo.de";
          description = "Browse SCAS test cases and compare editions";
          category = "SCAS";
          icon = "logos/scas-browser.svg";
          healthUrl = "https://scas.b3lo.de/healthz";
          statusUrl = "https://scas.b3lo.de/api/status";
        }
        {
          name = "SA3 Document Manager";
          url = "https://sa3.b3lo.de";
          description = "Filter meeting documents and build contribution tables";
          category = "Meetings";
          icon = "logos/sa3-doc-manager.svg";
          healthUrl = "https://sa3.b3lo.de/health";
          statusUrl = "https://sa3.b3lo.de/api/status";
        }
      ];

      jobs = {
        scas_update = {
          description = "Download changed SCAS documents and rebuild the SCAS database";
          type = "scas";
          schedule = "daily";
          operation = "update";
          runEtsi = true;
          latestOnly = true;
          timeout = 7200;
        };
        specs_sync = {
          description = "Sync configured Specs releases through the Specs role";
          type = "specs";
          schedule = "manual";
          operation = "sync";
          timeout = 7200;
        };
      };

      actions = {
        scas_update = {
          label = "Rebuild SCAS database";
          description = "Download changed SCAS documents and rebuild the canonical database";
          type = "job";
          job = "scas_update";
          confirm = true;
          timeout = 7200;
        };
        specs_sync = {
          label = "Fetch Spec Butler documents";
          description = "Run the Specs sync operation through the Specs role";
          type = "job";
          job = "specs_sync";
          confirm = true;
          timeout = 7200;
        };
      };

      notify = {
        enabled = !parallelRun;
        host = "mail.b3lo.de";
        port = 465;
        ssl = true;
        starttls = false;
        username = "hub@b3lo.de";
        sender = "hub@b3lo.de";
        recipients = [ "ben@b3lo.de" ];
        passwordFile = config.sops.secrets."glue_hub_mail_password".path;
      };

      daily.enable = !parallelRun;
    };

    specs = {
      enable = true;
      auth.operatorTokenFile = roleToken "specs";
      publicListener = "127.0.0.1:18092";
      extraEnvironment.SPEC_DOWNLOADER = "${inputs.spec-downloader}/spec_downloader.py";
      sync = {
        enable = false;
        releases = "i,j,k";
      };
    };

    scas = {
      enable = true;
      auth.operatorTokenFile = roleToken "scas";
      publicListener = "127.0.0.1:18093";
    };

    stats = {
      enable = true;
      fetch.enable = !parallelRun;
      extraEnvironmentFile =
        if parallelRun then null else config.sops.secrets."glue_gppstats_portal".path;
    };

    sa3 = {
      enable = true;
      auth.operatorTokenFile = roleToken "sa3";
      publicListener = "127.0.0.1:18094";
    };
  };

  # Per-role operator tokens stay outside the store. Read them with:
  #   sudo cat /var/lib/glue/<role>/operator-token
  system.activationScripts.glueOperatorTokens = {
    deps = [ "users" ];
    text = ''
      set -e
      ${pkgs.coreutils}/bin/install -d -m 0755 /var/lib/glue
      for role in ${lib.concatStringsSep " " authRoles}; do
        dir="/var/lib/glue/$role"
        ${pkgs.coreutils}/bin/install -d -m 0750 -o "glue-$role" -g "glue-$role" "$dir"
        token="$dir/operator-token"
        if [ ! -s "$token" ]; then
          (umask 077; ${pkgs.openssl}/bin/openssl rand -hex 32 > "$token")
        fi
        ${pkgs.coreutils}/bin/chown "glue-$role:glue-$role" "$token"
        ${pkgs.coreutils}/bin/chmod 0400 "$token"
      done
    '';
  };

  # LibreOffice is needed for legacy `.doc` -> `.docx` / PDF conversion:
  # SCAS ZIP ingest and Specs fetch discover `soffice` from PATH. Keep the
  # conversion memory bounded like the old Hub module did.
  systemd.services.glue-scas.path = [ pkgs.libreoffice ];
  systemd.services.glue-specs.path = [ pkgs.libreoffice ];
  systemd.services.glue-scas.serviceConfig = {
    MemoryHigh = "2G";
    MemoryMax = "3G";
    MemorySwapMax = "1G";
  };
  systemd.services.glue-specs.serviceConfig = {
    MemoryHigh = "2G";
    MemoryMax = "3G";
    MemorySwapMax = "1G";
  };

  # Parallel-run guard: install the units/configs without starting them. After
  # migration, start them explicitly with systemctl or flip parallelRun=false.
  systemd.services.glue-hub.wantedBy = lib.mkIf parallelRun (lib.mkForce [ ]);
  systemd.services.glue-specs.wantedBy = lib.mkIf parallelRun (lib.mkForce [ ]);
  systemd.services.glue-scas.wantedBy = lib.mkIf parallelRun (lib.mkForce [ ]);
  systemd.services.glue-stats.wantedBy = lib.mkIf parallelRun (lib.mkForce [ ]);
  systemd.services.glue-sa3.wantedBy = lib.mkIf parallelRun (lib.mkForce [ ]);

  # Pin the Glue service user/group IDs to the values already assigned on
  # nix-vps so the cutover never renumbers accounts or invalidates ownership
  # under /var/lib/glue. Keep the legacy service accounts after Phase 2 removes
  # the legacy modules: old state directories retain their numeric ownership
  # for rollback, mailserver's hub_mail_password secret is owned by 3gpp-hub,
  # and old files stay readable for inspection. During Phase 1 the legacy
  # modules define those accounts themselves.
  users.groups = lib.mkMerge [
    {
      glue-hub = {
        gid = 970;
      };
      glue-specs = {
        gid = 967;
      };
      glue-scas = {
        gid = 968;
      };
      glue-stats = {
        gid = 966;
      };
      glue-sa3 = {
        gid = 969;
      };
    }
    (lib.mkIf (!parallelRun) {
      "3gpp-hub" = {
        gid = 977;
      };
      "spec-butler" = {
        gid = 978;
      };
      sa3 = {
        gid = 975;
      };
      scas = {
        gid = 974;
      };
    })
  ];

  users.users = lib.mkMerge [
    {
      glue-hub = {
        uid = 973;
      };
      glue-specs = {
        uid = 970;
      };
      glue-scas = {
        uid = 971;
      };
      glue-stats = {
        uid = 969;
      };
      glue-sa3 = {
        uid = 972;
      };
    }
    (lib.mkIf (!parallelRun) {
      "3gpp-hub" = {
        isSystemUser = true;
        uid = 979;
        group = "3gpp-hub";
        home = "/var/lib/3gpp-hub";
        description = "Legacy 3GPP Hub account (compat)";
      };
      "spec-butler" = {
        isSystemUser = true;
        uid = 980;
        group = "spec-butler";
        home = "/var/lib/spec-butler";
        description = "Legacy Spec Butler account (compat)";
      };
      sa3 = {
        isSystemUser = true;
        uid = 978;
        group = "sa3";
        extraGroups = [ "caddy" ];
        home = "/var/www/sa3_document_manager";
        description = "Legacy SA3 Document Manager account (compat)";
      };
      scas = {
        isSystemUser = true;
        uid = 977;
        group = "scas";
        extraGroups = [ "3gpp-hub" ];
        home = "/var/www/scas_browser";
        description = "Legacy SCAS Browser account (compat)";
      };
    })
  ];

  # Dedicated sops secrets for Glue so the legacy services can keep their own
  # runtime files during the parallel run.
  sops.secrets."glue_hub_mail_password" = {
    owner = "glue-hub";
    group = "glue-hub";
    mode = "0400";
  };
  sops.secrets."glue_gppstats_portal" = {
    owner = "glue-stats";
    group = "glue-stats";
    mode = "0400";
  };

  # Public Caddy vhosts switch only at cutover, after the legacy modules are
  # removed from the host imports and parallelRun is set to false.
  services.caddy.virtualHosts = lib.mkIf (!parallelRun) {
    "butler.b3lo.de".extraConfig = ''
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
      reverse_proxy http://127.0.0.1:18092
    '';

    "hub.b3lo.de".extraConfig = ''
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
      reverse_proxy http://127.0.0.1:18091
    '';

    "sa3.b3lo.de".extraConfig = ''
      header / {
        Strict-Transport-Security "max-age=31536000; includeSubDomains"
          X-XSS-Protection "1; mode=block"
          Referrer-Policy "strict-origin-when-cross-origin"
          Permissions-Policy "camera=(), microphone=(), geolocation=()"
          X-Content-Type-Options "nosniff"
          X-Frame-Options "DENY"
      }
      reverse_proxy http://127.0.0.1:18094
    '';

    "scas.b3lo.de".extraConfig = ''
      header / {
        Strict-Transport-Security "max-age=31536000; includeSubDomains"
          X-XSS-Protection "1; mode=block"
          Referrer-Policy "strict-origin-when-cross-origin"
          Permissions-Policy "camera=(), microphone=(), geolocation=()"
          X-Content-Type-Options "nosniff"
          X-Frame-Options "DENY"
      }
      reverse_proxy http://127.0.0.1:18093
    '';
  };
}
