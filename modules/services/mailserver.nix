{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  snappymail_webroot = "/var/lib/snappymail";

  # SnappyMail falls back to data/_data_/_default_/domains/default.json
  # (localhost:143 plaintext IMAP) for domains without a matching config file.
  # Dovecot only exposes IMAPS on 993 (mailserver.enableImap = false), so
  # create the lorenzjoerg.de domain config explicitly. Values mirror the
  # working b3lo.de setup: IMAPS/993 and SMTPS/465 with certificate checks.
  snappymailLorenzDomain = pkgs.writeText "snappymail-lorenzjoerg.de.json" ''
    {
        "IMAP": {
            "host": "mail.b3lo.de",
            "port": 993,
            "type": 1,
            "timeout": 300,
            "shortLogin": false,
            "lowerLogin": true,
            "sasl": [
                "SCRAM-SHA3-512",
                "SCRAM-SHA-512",
                "SCRAM-SHA-256",
                "SCRAM-SHA-1",
                "PLAIN",
                "LOGIN"
            ],
            "ssl": {
                "verify_peer": true,
                "verify_peer_name": true,
                "allow_self_signed": false,
                "SNI_enabled": true,
                "disable_compression": true,
                "security_level": 1
            },
            "disabled_capabilities": [
                "METADATA",
                "OBJECTID",
                "PREVIEW",
                "STATUS=SIZE"
            ],
            "use_expunge_all_on_delete": false,
            "fast_simple_search": true,
            "force_select": false,
            "message_all_headers": false,
            "message_list_limit": 10000,
            "search_filter": ""
        },
        "SMTP": {
            "host": "mail.b3lo.de",
            "port": 465,
            "type": 1,
            "timeout": 60,
            "shortLogin": false,
            "lowerLogin": true,
            "sasl": [
                "SCRAM-SHA3-512",
                "SCRAM-SHA-512",
                "SCRAM-SHA-256",
                "SCRAM-SHA-1",
                "PLAIN",
                "LOGIN"
            ],
            "ssl": {
                "verify_peer": true,
                "verify_peer_name": true,
                "allow_self_signed": false,
                "SNI_enabled": true,
                "disable_compression": true,
                "security_level": 1
            },
            "useAuth": true,
            "setSender": false,
            "usePhpMail": false
        },
        "Sieve": {
            "host": "",
            "port": 4190,
            "type": 0,
            "timeout": 10,
            "shortLogin": false,
            "lowerLogin": true,
            "sasl": [
                "SCRAM-SHA3-512",
                "SCRAM-SHA-512",
                "SCRAM-SHA-256",
                "SCRAM-SHA-1",
                "PLAIN",
                "LOGIN"
            ],
            "ssl": {
                "verify_peer": true,
                "verify_peer_name": true,
                "allow_self_signed": false,
                "SNI_enabled": true,
                "disable_compression": true,
                "security_level": 1
            },
            "enabled": false
        },
        "whiteList": ""
    }
  '';

  snappymailDracula = pkgs.runCommand "snappymail-dracula" { } ''
        mkdir -p $out
        cp -r ${pkgs.snappymail}/* $out/

        mkdir -p $out/themes/Dracula

        cat > $out/themes/Dracula/styles.css <<'EOF'
    :root {
    	color-scheme: dark;

    	/* MAIN */
    	--main-color: #F8F8F2;              /* Foreground */
    	--main-bg-color: #282A36;          /* Background */
    	--main-bg-image: none;             /* url("images/background.png"); */
    	--main-bg-size: auto;
    	--main-bg-repeat: repeat;
    	--main-font-size: 14px;
    	--link-color: #bd93f9;             /* Cyan */
    	--border-color: #44475A;           /* Selection / borders */
    	--border-radius: 5px;
    	--hr-color: #44475A;

    	--panel-bg-clr: #21222C;           /* Background (dark) */

    	--warning-clr: #FFB86C;            /* Orange */
    	--warning-bg-clr: #2B2520;
    	--warning-border-clr: #FFB86C;

    	--error-clr: #FF5555;              /* Red */
    	--error-bg-clr: #2A1E23;
    	--error-border-clr: #FF5555;

    	--info-clr: #0081D6;               /* Functional Cyan from spec */
    	--info-bg-clr: #1D2530;
    	--info-border-clr: #0081D6;

    	/* LOADING */
    	--loading-color: #F8F8F2;
    	--loading-text-shadow: none;       /* 0px 1px 0px rgba(0, 0, 0, 0.5); */

    	/* LOGIN */
    	--login-color: #F8F8F2;
    	--login-bg-color: #21222C;
    	--login-box-shadow: 0px 2px 10px rgba(0,0,0,0.6);
    	--login-border: 1px solid #44475A;
    	--login-border-radius: 7px;

    	--spinner-color: #50FA7B;          /* Green */

    	/* MENU */
    	--dropdown-menu-color: #F8F8F2;
    	--dropdown-menu-bg-color: #282A36;
    	--dropdown-menu-hover-bg-color: #44475A;
    	--dropdown-menu-hover-color: #F8F8F2;
    	--dropdown-menu-disabled-color: #6272A4;  /* Comment */
    	--dropdown-menu-border-clr: rgba(0,0,0,.6);

    	/* FOLDERS */
    	--folders-color: #F8F8F2;
    	--folders-disabled-color: #6272A4;
    	--folders-selected-color: #F8F8F2;
    	--folders-selected-bg-color: #44475A;
    	--folders-focused-color: #F8F8F2;
    	--folders-focused-bg-color: #44475A;
    	--folders-hover-color: #F8F8F2;
    	--folders-hover-bg-color: #343746;
    	--folders-drop-color: #F8F8F2;
    	--folders-drop-bg-color: #BD93F9;  /* Purple accent */
    	--unread-count-color: #282A36;
    	--unread-count-bg-color: #FF79C6;  /* Pink badge */

    	/* SETTINGS */
    	--settings-menu-color: #F8F8F2;
    	--settings-menu-selected-color: #F8F8F2;
    	--settings-menu-selected-bg-color: #44475A;
    	--settings-menu-hover-color: #F8F8F2;
    	--settings-menu-hover-bg-color: #343746;

    	/* MESSAGES */
    	--message-list-toolbar-bg-color: #21222C;
    	--message-header-bg-clr: #343746;

    	/* DIALOGS */
    	--dialog-clr: #F8F8F2;
    	--dialog-bg-clr: #282A36;
    	--dialog-border-clr: rgba(0,0,0,.7);
    	--dialog-border-radius: 6px;

    	/* FORMS */
    	--btn-clr: #F8F8F2;
    	--btn-bg-clr: #44475A;
    	--btn-border-clr: #44475A;
    	--btn-border-radius: 3px;
    	--btn-success-bg-clr: #FF79C6;    
    	--btn-danger-bg-clr: #FF5555;      /* Red */

    	--input-clr: #F8F8F2;
    	--input-bg-clr: #282A36;
    	--input-border-clr: #44475A;
    	--input-border-radius: 3px;
    	--input-focus-border-clr: #BD93F9; /* Purple highlight */

    	/* TABLES */
    	--tr-hover-bg-clr: #343746;
    	--tr-odd-bg-clr: #21222C;          /* when striped */

    	/* TABS */
    	--tab-active-bg-clr: #282A36;
    	--tab-hover-border-clr: #44475A;

    	--smDialogShrink: 20px;
    	--smMainShadow: 0 2px 8px rgba(0, 0, 0, 0.5);
    }

    /* Default background for HTML message body */
    /* Isolated light iframe/container for incoming HTML mail */
    .mail-body,
    .message-body {
      background-color: #ffffff !important;
      color: #1e1e1e !important;
      color-scheme: light !important; /* Tells browser engine to force light rendering */
      border-radius: var(--border-radius);
      padding: 12px;
    }

    /* Ensure inner elements without explicit backgrounds inherit readable dark text */
    .mail-body *:not([style*="background"]) {
      color: inherit;
    }

    /* Toolbar + generic buttons */
    .toolbar {
      background-color: var(--panel-bg-clr);
      border-bottom: 1px solid var(--border-color);
    }

    /* Base Dracula button look */
    .toolbar .button,
    .toolbar .btn,
    .button,
    .btn {
      background-color: var(--btn-bg-clr);
      color: var(--btn-clr);
      border: 1px solid var(--btn-border-clr);
      border-radius: var(--btn-border-radius);
    }

    /* Hover state */
    .toolbar .button:hover,
    .toolbar .btn:hover,
    .button:hover,
    .btn:hover {
      background-color: var(--btn-success-bg-clr); /* subtle accent */
      color: #282A36; /* dark text on accent */
    }

    /* New message should NOT be hardcoded neon green */
    .toolbar .button.compose,
    .toolbar .button.new-message {
      background-color: var(--btn-bg-clr);
      color: var(--btn-clr);
      border-color: var(--btn-border-clr);
    }

    /* Optional: slightly stronger hover just for New message */
    .toolbar .button.compose:hover,
    .toolbar .button.new-message:hover {
      background-color: var(--btn-success-bg-clr);
      color: #282A36;
    }

    /* Base Unread: Pink accent bar, normal background */
    .messageListItem.unseen {
      background-color: #FF79C622;
      border-left: 4px solid #FF79C6;
    }

    /* Base Selected: Purple accent bar, elevated background */
    .messageListItem.selected {
      background-color: #BD93F922;
      border-left: 4px solid #BD93F9;
      outline: 1px solid #BD93F9; /* Dracula Cyan for high contrast focus */
      outline-offset: -1px;
    }

    /* COMBINED STATES (Explicit overrides to prevent visual merging) */

    /* Unread + Selected: Keeps Unread Pink bar, uses Selected Purple background */
    .messageListItem.unseen.selected {
      background-color: #FF79C622;
      border-left-color: #FF79C6; 
    }

    /* Unread + Selected + Focused: Distinct background + Pink bar + Cyan outline */
    .messageListItem.unseen.selected.focused,
    .messageListItem.unseen.selected:focus {
      background-color: #FF79C622; /* Brighter surface so it pops against base selected */
      border-left-color: #FF79C6;
      outline: 1px solid #FF79C6;
      outline-offset: -1px;
    }

    /* LOGIN
       The login page uses the global `webmail.theme` (the per-account theme
       only applies after sign-in), so make it match Dracula as well. */
    .LoginView form {
      background-color: var(--login-bg-color);
      border: var(--login-border);
      color: var(--login-color);
    }

    .LoginView form * {
      color: var(--login-color);
    }

    .LoginView input {
      background-color: #282A36;
      border: 1px solid #44475A;
      color: #F8F8F2;
    }

    .LoginView input:hover,
    .LoginView input:focus {
      border-color: #BD93F9;
      outline: none;
    }

    .LoginView .buttonLogin {
      background-color: #BD93F9; /* Dracula Purple */
      border-color: #BD93F9;
      color: #282A36;
      font-weight: 600;
    }

    .LoginView .buttonLogin:hover,
    .LoginView .buttonLogin:focus,
    .LoginView .buttonLogin:active {
      background-color: #FF79C6; /* Dracula Pink */
      border-color: #FF79C6;
      color: #282A36;
    }

    EOF
  '';
in
{
  imports = [ inputs.nixos-mailserver.nixosModules.default ];

  # nixpkgs 26.11 updated postfix-tlspol to 1.17.1 (go.mod requires Go
  # >= 1.27.5) before its Go bump landed; build only this package with
  # unstable's Go 1.27.5 so other Go packages keep their cached builds.
  nixpkgs.overlays = [
    (final: prev: {
      postfix-tlspol = prev.postfix-tlspol.override {
        buildGo127Module = prev.callPackage "${prev.path}/pkgs/build-support/go/module.nix" {
          go = final.unstable.go_1_27;
        };
      };
    })
  ];

  services.caddy.virtualHosts."mail.b3lo.de".extraConfig = ''
    # SnappyMail sets its own CSP/Referrer-Policy; only add what's missing.
    header / {
      Strict-Transport-Security "max-age=31536000; includeSubDomains"
      X-Content-Type-Options "nosniff"
      X-Frame-Options "DENY"
    }
    root * ${snappymailDracula}
    php_fastcgi unix/${config.services.phpfpm.pools.snappymail.socket}
    file_server
    encode gzip

    @writable path_regexp writable ^/data/(.*)$
    handle @writable {
      root * ${snappymail_webroot}
      php_fastcgi unix/${config.services.phpfpm.pools.snappymail.socket}
    }
  '';

  sops.secrets."hub_mail_password" = {
    owner = "3gpp-hub";
    group = "3gpp-hub";
    mode = "0400";
  };

  # bcrypt hashes for the human accounts, migrated from the hand-placed
  # /etc/ben_mailpw + /etc/lisanne_mailpw files. Dovecot reads them at
  # login time, hence owner dovecot2.
  # Plaintext password for the 3gpp@ service mailbox. Dovecot hashes it into
  # its passwd file at activation; the same secret can later be consumed by
  # Glue/Mirko for mailbox access.
  sops.secrets."mail/3gpp_password" = { };

  sops.secrets."mail/ben_hashed_password" = {
    owner = "dovecot2";
    mode = "0400";
  };
  sops.secrets."mail/lisanne_hashed_password" = {
    owner = "dovecot2";
    mode = "0400";
  };
  sops.secrets."mail/kontakt_hashed_password" = {
    owner = "dovecot2";
    mode = "0400";
  };

  ###############
  # Mailserver
  ###############
  mailserver = {
    stateVersion = 5;
    enable = true;
    fqdn = "mail.b3lo.de";
    domains = [ "b3lo.de" "lorenzjoerg.de" ];

    listeners.manageSieve.enable = true;

    fullTextSearch = {
      enable = true;
      # index new email as they arrive
      autoIndex = true;
      # only query index
      fallback = false;
    };

    # Cap every mailbox so public SMTP cannot fill the shared root filesystem.
    quota.defaults.perUser = "15G";

    # A list of all login accounts. To create the password hashes, use
    # nix-shell -p mkpasswd --run 'mkpasswd -sm bcrypt'
    accounts = {
      "3gpp@b3lo.de" = {
        passwordFile = config.sops.secrets."mail/3gpp_password".path;
      };
      "ben@b3lo.de" = {
        hashedPasswordFile = config.sops.secrets."mail/ben_hashed_password".path;
        aliases = [
          "me@b3lo.de"
          "security@b3lo.de"
          "ben-bsi@b3lo.de"
        ];
      };
      "lisanne-bsi@b3lo.de" = {
        hashedPasswordFile = config.sops.secrets."mail/lisanne_hashed_password".path;
        aliases = [ "lisanne@b3lo.de" ];
      };
      "hub@b3lo.de" = {
        passwordFile = config.sops.secrets."hub_mail_password".path;
      };
      "kontakt@lorenzjoerg.de" = {
        hashedPasswordFile = config.sops.secrets."mail/kontakt_hashed_password".path;
      };
    };

    #certificateScheme = "manual";
    x509.certificateFile = "/etc/ssl/private/mailserver/fullchain.pem";
    x509.privateKeyFile = "/etc/ssl/private/mailserver/privkey.pem";
  };
  users.groups.mail = { }; # Ensure group exists

  users.users.postfix.extraGroups = [ "mail" ];
  users.users.dovecot2.extraGroups = [ "mail" ];

  systemd.services.link-caddy-mailserver-certs = {
    wantedBy = [ "multi-user.target" ];
    before = [
      "postfix.service"
      "dovecot2.service"
    ];
    script = ''
      CERT_SRC_DIR="/var/lib/caddy/.local/share/caddy/certificates/acme-v02.api.letsencrypt.org-directory/mail.b3lo.de"
      CERT_DST_DIR="/etc/ssl/private/mailserver"

      mkdir -p $CERT_DST_DIR

      ln -sf $CERT_SRC_DIR/mail.b3lo.de.crt $CERT_DST_DIR/fullchain.pem
      ln -sf $CERT_SRC_DIR/mail.b3lo.de.key $CERT_DST_DIR/privkey.pem

      chmod 640 $CERT_DST_DIR/*
      chown caddy:mail $CERT_DST_DIR/*
    '';
    serviceConfig = {
      Type = "oneshot";
    };
  };

  ###############
  # Snappymail
  ###############
  # Dedicated user for the webmail PHP pool, so webmail code/data never
  # runs with the caddy identity (which also holds every TLS private key
  # and serves the Grav site). Caddy only needs group access to the
  # PHP-FPM socket (see the pool's listen.group below). Ownership of the
  # whole data tree is enforced by the activation script below (a tmpfiles
  # `z` line proved unreliable for the pre-existing tree).
  users.users.snappymail = {
    isSystemUser = true;
    group = "snappymail";
  };
  users.groups.snappymail = { };

  systemd.tmpfiles.rules = [
    "d ${snappymail_webroot} 0750 snappymail snappymail - -"
    "d /var/cache/mail-backup 0700 root root - -"
  ];

  # SnappyMail's login page uses the global `webmail.theme`; per-account
  # themes only kick in after sign-in. Older setups used the Nextcloud theme
  # here, which renders a black login page with a blue Nextcloud button when
  # run standalone. Point it (and fresh installs) at the Dracula theme.
  system.activationScripts.snappymail-dracula = ''
    cfgDir="${snappymail_webroot}/_data_/_default_/configs"
    cacheDir="${snappymail_webroot}/_data_/_default_/cache"
    cfg="$cfgDir/application.ini"
    changed=0

    ${pkgs.coreutils}/bin/install -d -o snappymail -g snappymail -m 0750 "$cfgDir" "$cacheDir"

    # The data tree predates the dedicated snappymail user; subdirs like
    # _data_/_default_/domains|plugins|storage were still caddy-owned
    # (0700), which made SnappyMail fatal with an empty HTTP 500. Re-own
    # the whole tree on every activation.
    if [ -d "${snappymail_webroot}" ]; then
      ${pkgs.coreutils}/bin/chown -R snappymail:snappymail "${snappymail_webroot}"
    fi

    # Domain-specific IMAP/SMTP settings for the lorenzjoerg.de mailbox.
    domainsDir="${snappymail_webroot}/_data_/_default_/domains"
    ${pkgs.coreutils}/bin/install -d -o snappymail -g snappymail -m 0750 "$domainsDir"
    ${pkgs.coreutils}/bin/install -o snappymail -g snappymail -m 0640 \
      ${snappymailLorenzDomain} "$domainsDir/lorenzjoerg.de.json"

    if [ ! -f "$cfg" ]; then
      printf '%s\n' '[webmail]' 'theme = "Dracula@custom"' > "$cfg"
      changed=1
    elif ${pkgs.gnugrep}/bin/grep -qE '^theme[[:space:]]*=[[:space:]]*"NextcloudV25\+"$' "$cfg"; then
      ${pkgs.gnused}/bin/sed -i -E 's#^theme[[:space:]]*=[[:space:]]*"NextcloudV25\+"$#theme = "Dracula@custom"#' "$cfg"
      changed=1
    fi
    ${pkgs.coreutils}/bin/chown snappymail:snappymail "$cfg"
    ${pkgs.coreutils}/bin/chmod 0640 "$cfg"

    # Drop compiled templates so the updated theme CSS is picked up.
    if [ "$changed" = 1 ]; then
      ${pkgs.findutils}/bin/find "$cacheDir" -mindepth 1 -delete
    fi
  '';

  # PHP-FPM running as the dedicated snappymail user; Caddy reaches the
  # socket via the caddy group (0660 instead of the previous 0600/caddy).
  services.phpfpm.pools.snappymail = {
    user = "snappymail";
    group = "snappymail";
    phpOptions = {
      "upload_max_filesize" = "100M";
      "post_max_size" = "50M";
    };
    settings = {
      "pm" = "dynamic";
      "pm.max_children" = "5";
      "pm.start_servers" = "2";
      "pm.min_spare_servers" = "1";
      "pm.max_spare_servers" = "3";
      "listen.owner" = "snappymail";
      "listen.group" = "caddy";
      "listen.mode" = "0660";
      # Send PHP errors to the journal (parity with the Grav pool);
      # without this, worker fatals vanish and webmail just shows a 500.
      "php_admin_value[error_log]" = "stderr";
      "php_admin_flag[log_errors]" = true;
      "catch_workers_output" = true;
    };
  };

  ###############
  # Mail Backup
  ###############
  # Encrypted restic backup of /var/vmail. The repository lives inside the
  # OpenCloud user storage (same place as the old plaintext rsync copy),
  # but anyone browsing that folder now only sees encrypted chunks. Note
  # this still protects only against deletion/corruption on this host --
  # for real durability, point RESTIC_REPOSITORY at an off-host target
  # (another machine, storage box, ...) and keep the password in sops.
  sops.secrets."mail_backup/restic_password" = { };

  systemd = {
    services.mail-to-opencloud-backup = {
      description = "Encrypted restic backup of the mailspool to OpenCloud storage";

      path = with pkgs; [ restic ];

      serviceConfig = {
        Type = "oneshot";
        # Run as root to read the whole mailspool (0700 virtualMail tree)
        User = "root";

        ProtectSystem = "strict";
        # restic uploads via temp packs in $TMPDIR; /tmp is read-only
        # under ProtectSystem=strict without a private tmp mount.
        PrivateTmp = true;
        ReadWritePaths = [
          "/var/vmail"
          "/var/cache/mail-backup"
          "/var/lib/opencloud/storage/users/users/aeb91904-01ed-4b87-84e9-8a88a161fee5/Sonstiges"
        ];
        ProtectHome = true;
        NoNewPrivileges = true;

        Environment = [
          "RESTIC_CACHE_DIR=/var/cache/mail-backup"
          "HOME=/var/cache/mail-backup"
        ];

        StandardOutput = "journal";
        StandardError = "journal";

        # Let OpenCloud rescan its storage after new chunks land there.
        ExecStopPost = "/run/current-system/sw/bin/systemctl restart opencloud.service";
      };

      script = ''
        set -eu

        REPO="/var/lib/opencloud/storage/users/users/aeb91904-01ed-4b87-84e9-8a88a161fee5/Sonstiges/MailBackup.restic"
        export RESTIC_REPOSITORY="$REPO"
        export RESTIC_PASSWORD_FILE="${config.sops.secrets."mail_backup/restic_password".path}"

        mkdir -p "$REPO"
        if ! restic cat config >/dev/null 2>&1; then
          restic init
        fi

        restic backup /var/vmail --tag mail --exclude=".Trash"
        restic forget --keep-daily 14 --prune

        # The repo sits in OpenCloud-owned storage; hand ownership back.
        chown -R opencloud:opencloud "$REPO"

        echo "Mail backup completed successfully"
      '';
    };

    timers.mail-to-opencloud-backup = {
      description = "Daily mail to Opencloud backup";
      wantedBy = [ "timers.target" ];

      # Run daily at 2 AM
      timerConfig = {
        OnCalendar = "*-*-* 02:34:13 Europe/Berlin";
        Persistent = true; # catch up if system was down
      };

      # Associate with service
      partOf = [ "mail-to-opencloud-backup.service" ];
    };
  };

}
