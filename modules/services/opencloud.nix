{
  config,
  lib,
  pkgs,
  ...
}:

let
  domain = "cloud.b3lo.de";
  collaboraDomain = "oo.b3lo.de";
in
{
  # 1. OpenCloud Service
  services.opencloud = {
    enable = true;
    package = pkgs.opencloud;
    url = "https://${domain}";
    # Configure OpenCloud to use Collabora
    settings = {
      # These settings depend on the specific OpenCloud version structure
      # but generally follow the OCIS/Go-backend pattern:
      wopi = {
        wopi_server_url = "https://${collaboraDomain}";
        insecure = false;
      };

      sharing = {
        events = {
          tls_insecure = false;
        };
      };

      collaboration = {
        enable = true;
      };

      frontend = {
        archiver = {
          max_size = 10737418240;
          max_num_files = 50000;
        };
      };
    };

    # Service-account secret injected out-of-band at service start
    # (module option overrides settings; keeps the secret out of the nix store).
    environmentFile = "/run/opencloud-service-account.env";

    # Environment variables for sensitive or specific runtime config
    environment = {
      # debug logs can capture request/auth details; info is enough here.
      OC_LOG_LEVEL = "info";

      # ========== TLS & Proxy ==========
      OC_INSECURE = "true";
      PROXY_TLS = "false";

      # ========== URL Configuration ==========
      OCIS_URL = "https://${domain}";
      OCIS_DOMAIN = "${domain}";

      # ========== CSP Configuration ==========
      PROXY_CSP_CONFIG_FILE_LOCATION = "/etc/opencloud/csp.yaml";

      # ========== Enable Services ==========
      OC_ADD_RUN_SERVICES = "collaboration,wopi";

      # ========== Collaboration Service ==========
      COLLABORATION_APP_NAME = "CollaboraOnline";
      COLLABORATION_APP_PRODUCT = "Collabora";
      COLLABORATION_APP_ADDR = "https://${collaboraDomain}";
      COLLABORATION_APP_INSECURE = "false";
      COLLABORATION_WOPI_SRC = "https://${domain}";
      COLLABORATION_HTTP_ADDR = "127.0.0.1:9300";
      COLLABORATION_GRPC_ADDR = "127.0.0.1:9301";

      # ========== Collaboration Store Configuration ==========
      COLLABORATION_STORE = "nats-js-kv";
      COLLABORATION_STORE_NODES = "127.0.0.1:9233";
      COLLABORATION_STORE_DATABASE = "collaboration";
      COLLABORATION_STORE_TTL = "30m";

      # ========== Proof Keys Configuration ==========
      # Collabora (below) is currently disabled, so document editing is
      # dormant either way. When re-enabling it, provision WOPI proof keys
      # on both sides and flip this to "false" in the same change.
      COLLABORATION_APP_PROOF_DISABLE = "true";
    };
  };

  sops.secrets."opencloud/service_account_secret" = {
    mode = "0600";
  };

  # Runs as root, because the sops secret is root-only. OpenCloud itself runs
  # as the `opencloud` user and reads the generated env file.
  systemd.services.opencloud-service-account-env = {
    description = "Create OpenCloud service-account environment file";
    after = [ "sops-nix.service" ];
    wants = [ "sops-nix.service" ];

    serviceConfig = {
      Type = "oneshot";
      ExecStart = pkgs.writeShellScript "opencloud-service-account-env" ''
        umask 077
        secret="$(tr -d '\r\n' < ${
          lib.escapeShellArg config.sops.secrets."opencloud/service_account_secret".path
        })"
        printf 'OC_SERVICE_ACCOUNT_ID=%s\nOC_SERVICE_ACCOUNT_SECRET=%s\n' \
          ${lib.escapeShellArg "6e4a83fd-7bba-4630-8993-13e3aff18f53"} \
          "$secret" > /run/opencloud-service-account.env
      '';
    };
  };

  systemd.services.opencloud-init-config = {
    after = [ "opencloud-service-account-env.service" ];
    wants = [ "opencloud-service-account-env.service" ];
  };

  systemd.services.opencloud = {
    after = [ "opencloud-service-account-env.service" ];
    wants = [ "opencloud-service-account-env.service" ];
  };

  environment.etc."opencloud/csp.yaml".text = ''
    directives:
      child-src:
        - "'self'"
      connect-src:
        - "'self'"
        - "blob:"
        - "https://raw.githubusercontent.com/opencloud-eu/awesome-apps/"
        - "https://update.opencloud.eu/"
      default-src:
        - "'none'"
      font-src:
        - "'self'"
      frame-ancestors:
        - "'self'"
      frame-src:
        - "'self'"
        - "blob:"
        - "https://embed.diagrams.net/"
        - "https://${collaboraDomain}/"
        - "https://docs.opencloud.eu"
      img-src:
        - "'self'"
        - "data:"
        - "blob:"
        - "https://raw.githubusercontent.com/opencloud-eu/awesome-apps/"
        - "https://tile.openstreetmap.org/"
        - "https://${collaboraDomain}/"
      manifest-src:
        - "'self'"
      media-src:
        - "'self'"
      object-src:
        - "'self'"
        - "blob:"
      script-src:
        - "'self'"
        - "'unsafe-inline'"
      style-src:
        - "'self'"
        - "'unsafe-inline'"
  '';

  # 2. Collabora Online (CODE) Service
  # Disabled for now: it was held back over an insecure dependency. As of
  # the currently locked inputs the whole chain (collabora-online
  # 25.04.12-4, libreoffice-collabora, poco, ...) evaluates and builds
  # with meta.insecure = false, so re-enabling should be a one-line flip
  # plus the WOPI proof-key provisioning noted above. Keep it that way:
  # only flip enable after a test build of the toplevel succeeds.
  services.collabora-online = {
    enable = false;
    port = 9980;

    settings = {
      # SSL is handled by Caddy, so we terminate it there
      ssl = {
        enable = false;
        termination = true;
      };

      # Network settings: Listen only on localhost. post_allow is the
      # set of reverse-proxy IPs allowed to POST to coolwsd: loopback only.
      net = {
        proto = "IPv4";
        listen = "loopback";
        post_allow = [
          "127.0.0.1"
          "::1"
        ];
      };

      # Admin console stays off (no credentials provisioned at all); if it
      # is ever enabled, put the password in a sops secret, never here.
      admin_console.enable = "false";

      # WOPI Host: only the OpenCloud origin may talk WOPI to Collabora.
      storage = {
        wopi = {
          "@allow" = true;
          host = [ "${domain}" ];
        };
      };

      server_name = "${collaboraDomain}";
    };
  };

  # 3. Caddy Reverse Proxy
  services.caddy = {
    virtualHosts = {
      # Proxy for OpenCloud
      "${domain}" = {
        extraConfig = ''
          # OpenCloud sets its own CSP/nosniff/referrer headers; only add
          # the missing HSTS here.
          header / {
            Strict-Transport-Security "max-age=31536000; includeSubDomains"
          }
          reverse_proxy http://127.0.0.1:9200 {
            # Pass correct headers so OpenCloud knows the real client IP
            header_up X-Real-IP {remote}
            header_up X-Forwarded-For {remote}
            header_up X-Forwarded-Proto https 
            header_up X-Forwarded-Port 443
            header_up Upgrade {>Upgrade}
            header_up Connection {>Connection}
          }
        '';
      };

      # Proxy for Collabora Online
      "${collaboraDomain}" = {
        extraConfig = ''
          # Collabora is framed by OpenCloud, so no X-Frame-Options DENY
          # here; confine framing to the cloud origin via CSP instead.
          header / {
            Strict-Transport-Security "max-age=31536000; includeSubDomains"
            Content-Security-Policy "frame-ancestors https://${domain}"
            X-Content-Type-Options "nosniff"
            Referrer-Policy "strict-origin-when-cross-origin"
            Permissions-Policy "camera=(), microphone=(), geolocation=()"
          }
          reverse_proxy http://127.0.0.1:9980 {
            # Collabora uses WebSockets, Caddy handles this automatically
            header_up Host {host}
            header_up X-Real-IP {remote}
            header_up X-Forwarded-For {remote}
            header_up X-Forwarded-Proto https
            header_up X-Forwarded-Port 443
          }
        '';
      };
    };
  };

  # Firewall: Open ports 80 and 443 for Caddy
  networking.firewall.allowedTCPPorts = [
    80
    443
  ];
}
