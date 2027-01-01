# Edit this configuration file to define what should be installed on
# your system. Help is available in the configuration.nix(5) man page, on
# https://search.nixos.org/options and in the NixOS manual (`nixos-help`).

{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    ../../modules/common.nix
    ../../modules/unfree.nix
    ../../modules/services/glue.nix
    ../../modules/services/wireguard.nix
    ../../modules/services/mailserver.nix
    ../../modules/services/immich.nix
    ../../modules/services/n8n.nix
    ../../modules/services/opencloud.nix
    ../../modules/services/staple-scheduler.nix
    ../../modules/sops.nix
  ];

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # Allow ben to push locally built (unsigned) store paths to this host
  # during remote switches from the dev machine.
  nix.settings.trusted-users = [ "ben" ];

  # linux kernel package
  boot.kernelPackages = pkgs.linuxPackages_latest;

  security.apparmor = {
    enable = true;
    killUnconfinedConfinables = true;
  };

  boot.kernelParams = [
    # Don't merge slabs
    "slab_nomerge"

    # Overwrite free'd pages
    "page_poison=1"

    # Enable page allocator randomization
    "page_alloc.shuffle=1"

    # Disable debugfs
    "debugfs=off"
  ];

  boot.blacklistedKernelModules = [
    # Obscure network protocols
    "ax25"
    "netrom"
    "rose"

    # Old or rare or insufficiently audited filesystems
    "adfs"
    "affs"
    "bfs"
    "befs"
    "cramfs"
    "efs"
    "erofs"
    "exofs"
    "freevxfs"
    "f2fs"
    "hfs"
    "hpfs"
    "jfs"
    "minix"
    "nilfs2"
    "ntfs"
    "omfs"
    "qnx4"
    "qnx6"
    "sysv"
    "ufs"
  ];

  # Hide kptrs even for processes with CAP_SYSLOG
  boot.kernel.sysctl."kernel.kptr_restrict" = lib.mkOverride 500 2;

  # Disable bpf() JIT (to eliminate spray attacks)
  boot.kernel.sysctl."net.core.bpf_jit_enable" = false;

  # Disable ftrace debugging
  boot.kernel.sysctl."kernel.ftrace_enabled" = lib.mkForce null;

  # Additional hardening sysctls that do not affect legitimate local
  # operation (only volunteered services on a VPS, no desktop tooling):
  # - yama: only ancestors may ptrace a process (strace of own children OK)
  # - dmesg_restrict: kernel log needs CAP_SYSLOG/root
  # - unprivileged_bpf_disabled=2: no unprivileged bpf() at all
  # - userfaultfd: off for unprivileged users (kernel exploit primitive)
  # - suid_dumpable=0: no core dumps of setuid binaries
  # - sysrq=0: Magic SysRq keys off (provider console still works)
  boot.kernel.sysctl."kernel.yama.ptrace_scope" = 1;
  boot.kernel.sysctl."kernel.dmesg_restrict" = 1;
  boot.kernel.sysctl."kernel.unprivileged_bpf_disabled" = 2;
  boot.kernel.sysctl."vm.unprivileged_userfaultfd_disable" = 1;
  boot.kernel.sysctl."fs.suid_dumpable" = 0;
  boot.kernel.sysctl."kernel.sysrq" = 0;
  boot.kernel.sysctl."fs.protected_hardlinks" = 1;
  boot.kernel.sysctl."fs.protected_symlinks" = 1;
  boot.kernel.sysctl."net.ipv4.tcp_syncookies" = 1;

  # NOTE: security.lockKernelModules intentionally NOT set -- wireguard
  # (and netfilter helpers) are loadable modules that services expect to
  # autoload after boot; locking would break the VPN.

  # Enable strict reverse path filtering (that is, do not attempt to route
  # packets that "obviously" do not belong to the iface's network; dropped
  # packets are logged as martians).
  boot.kernel.sysctl."net.ipv4.conf.all.log_martians" = true;
  boot.kernel.sysctl."net.ipv4.conf.all.rp_filter" = "1";
  boot.kernel.sysctl."net.ipv4.conf.default.log_martians" = true;
  boot.kernel.sysctl."net.ipv4.conf.default.rp_filter" = "1";

  # Ignore broadcast ICMP (mitigate SMURF)
  boot.kernel.sysctl."net.ipv4.icmp_echo_ignore_broadcasts" = true;

  # Ignore incoming ICMP redirects (note: default is needed to ensure that the
  # setting is applied to interfaces added after the sysctls are set)
  boot.kernel.sysctl."net.ipv4.conf.all.accept_redirects" = false;
  boot.kernel.sysctl."net.ipv4.conf.all.secure_redirects" = false;
  boot.kernel.sysctl."net.ipv4.conf.default.accept_redirects" = false;
  boot.kernel.sysctl."net.ipv4.conf.default.secure_redirects" = false;
  boot.kernel.sysctl."net.ipv6.conf.all.accept_redirects" = false;
  boot.kernel.sysctl."net.ipv6.conf.default.accept_redirects" = false;

  # Ignore outgoing ICMP redirects (this is ipv4 only)
  boot.kernel.sysctl."net.ipv4.conf.all.send_redirects" = false;
  boot.kernel.sysctl."net.ipv4.conf.default.send_redirects" = false;

  # garbage collection
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 7d";
  };

  # optimise store on every build
  nix.settings.auto-optimise-store = true;

  # Rebuilds are manual and driven by this flake.
  system.autoUpgrade.enable = false;

  # Use the GRUB 2 boot loader.
  boot.loader.grub.enable = true;
  boot.loader.grub.device = "/dev/sda"; # or "nodev" for efi only

  networking.hostName = "nix-vps"; # Define your hostname.

  # Headless server: declarative networkd instead of NetworkManager.
  # ens18 gets DHCP (see hardware-configuration.nix
  # networking.useDHCP).
  networking.networkmanager.enable = false;
  networking.useNetworkd = true;

  # Full recursive, DNSSEC-validating resolver for the mailserver's
  # DNSSEC/DANE checks. Unbound listens on 127.0.0.1:53 and the unbound
  # module sets resolvconf.useLocalResolver, so /etc/resolv.conf points
  # at 127.0.0.1. This also satisfies the mailserver dnsResolver
  # assertion. networkd defaults to services.resolved.enable, so
  # disable it explicitly (a plain false beats that mkDefault).
  services.resolved.enable = false;

  # Forward over DNS-over-TLS so a provider resolver that rewrites or
  # filters queries cannot downgrade anything; DNSSEC is still
  # validated locally by Unbound against the root trust anchor.
  services.unbound = {
    enable = true;
    settings.forward-zone = [
      {
        name = ".";
        # Required: @853#name alone does not enable TLS, Unbound would
        # otherwise send plaintext queries to the TLS port and time out.
        forward-tls-upstream = true;
        forward-addr = [
          "1.1.1.1@853#cloudflare-dns.com"
          "1.0.0.1@853#cloudflare-dns.com"
          "9.9.9.9@853#dns.quad9.net"
          "149.112.112.112@853#dns.quad9.net"
        ];
      }
    ];
  };

  # Set your time zone.
  time.timeZone = "Europe/Berlin";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";
  console = {
    font = "Lat2-Terminus16";
    keyMap = lib.mkForce "us";
  };

  programs.fish.enable = true;

  # Hermes Agent's managed Python/Node runtimes are generic glibc binaries.
  programs.nix-ld.enable = true;

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.ben = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
    ]; # Enable ‘sudo’ for the user. (caddy/nextcloud dropped: stale)
    shell = pkgs.fish;
  };

  # Grav PHP runs under its own identity, separate from Caddy (which holds
  # every TLS private key). The deployment tree is outside Nix; the guarded
  # activation below makes it readable by Grav and read-only for Caddy.
  users.groups.grav = { };
  users.users.grav = {
    isSystemUser = true;
    group = "grav";
  };
  # PHP-created files stay grav:grav; let Caddy read them without write access.
  users.users.caddy.extraGroups = [ "grav" ];
  # Make the group explicit in the unit too. Besides guaranteeing systemd
  # applies it, this changes the unit so Caddy restarts and drops any process
  # started before the group membership existed.
  systemd.services.caddy.serviceConfig.SupplementaryGroups = [ "grav" ];

  users.defaultUserShell = pkgs.fish;

  sops.defaultSopsFile = ../../secrets/nix-vps.yaml;
  sops.age.keyFile = "/var/lib/sops-nix/pq-age-key.txt";
  sops.age.sshKeyPaths = lib.mkForce [ ];

  allowUnfreePackages = [ "corefonts" ];

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    vim # Do not forget to add an editor to edit configuration.nix! The Nano editor is also installed by default.
    git
    neovim
    curl
    fd
    ripgrep
    bat
    eza
    dust
    ffmpeg
    exiftool
    htop
    jq
    wget
    snappymail
    yazi
    opencode
  ];

  # Enable the OpenSSH daemon. Public on :22, but strictly key-only:
  # AuthenticationMethods + no keyboard-interactive means PAM passwords
  # (e.g. ben's sudo password, managed imperatively -- mutableUsers stays
  # enabled) cannot be used to log in over SSH at all. fail2ban (below)
  # throttles the remaining guessing/scanning.
  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false; # public key only
      KbdInteractiveAuthentication = false;
      AuthenticationMethods = "publickey";
      AllowUsers = [ "ben" ];
      MaxAuthTries = 3;
      PermitEmptyPasswords = false;
    };
  };

  # Rate-limit credential guessing. The sshd jail is added automatically
  # (systemd journal backend); postfix/dovecot jails cover SMTP/IMAP auth
  # -- which also throttles webmail guessing, since SnappyMail logs in
  # against Dovecot. SnappyMail itself has no login rate limit, so this
  # is the effective brake for webmail too. Verify after deploy with
  # `fail2ban-client status <jail>`.
  services.fail2ban = {
    enable = true;
    maxretry = 5;
    jails = {
      # journalmatch takes journal *fields*, not journalctl's `-u`
      # shorthand -- `-u` made fail2ban crash with "Invalid match".
      # (The dovecot unit is dovecot.service, not dovecot2.service;
      # postfix logs split across postfix.service and postfix@-.service.)
      postfix.settings = {
        filter = "postfix";
        journalmatch = "_SYSTEMD_UNIT=postfix.service _SYSTEMD_UNIT=postfix@-.service";
      };
      dovecot.settings = {
        filter = "dovecot[mode=aggressive]";
        journalmatch = "_SYSTEMD_UNIT=dovecot.service";
        maxretry = 5;
      };
    };
  };

  services.caddy = {
    enable = true;
    # No unauthenticated loopback admin API. NixOS rebuilds restart Caddy
    # instead of using `caddy reload` against that API.
    enableReload = false;
    globalConfig = ''
      admin off
      key_type p384
    '';
    virtualHosts."b3lo.de".extraConfig = ''
      header / {
      	Strict-Transport-Security "max-age=31536000; includeSubDomains"
      	  X-XSS-Protection "1; mode=block"
      	  X-Content-Type-Options "nosniff"
      	  X-Frame-Options "DENY"
      	  Referrer-Policy "strict-origin-when-cross-origin"
      	  Permissions-Policy "camera=(), microphone=(), geolocation=()"
      }
      encode gzip
      file_server
      root * /var/www/MimaSim/web
    '';
    virtualHosts."lorenzjoerg.de".extraConfig = ''
      header / {
      	Strict-Transport-Security "max-age=31536000; includeSubDomains"
      	  X-XSS-Protection "1; mode=block"
      	  X-Content-Type-Options "nosniff"
      	  X-Frame-Options "DENY"
      	  Referrer-Policy "strict-origin-when-cross-origin"
      	  Permissions-Policy "camera=(), microphone=(), geolocation=()"
      }
      encode gzip
      root * /var/www/grav

      # Grav security rules from webserver-configs/Caddyfile. Caddy does not
      # honor .htaccess, and directives outside `route` are reordered, so the
      # deny rules and fallback rewrite must run top to bottom here.
      @denied_dirs path_regexp (?i)^/(\.git|cache|bin|logs|backups?|tmp|webserver-configs|tests)/
      @denied_user_config path_regexp (?i)^/user/(env/[^/]+/)?config/
      @denied_user_accounts {
        path_regexp (?i)^/user/(env/[^/]+/)?accounts/
        not path_regexp (?i)^/user/(env/[^/]+/)?accounts/[^/]+/[^/]+\.(jpe?g|png|gif|webp|avif|bmp|ico)$
      }
      @denied_user_data {
        path_regexp (?i)^/user/(env/[^/]+/)?data/
        not path_regexp (?i)\.(jpe?g|png|gif|webp|avif|bmp|ico|mp4|webm|ogg|ogv|mov|mp3|wav|m4a|flac|pdf)$
      }
      @denied_cache_scripts path_regexp (?i)^/(images|assets)/.*\.(php|php2|php3|php4|php5|php7|php8|phar|phtml|pht|phtm|phps|pl|py|cgi|sh|bat)$
      @denied_system path_regexp (?i)^/(system|vendor)/.*\.(txt|xml|md|html|htm|shtml|shtm|json|yaml|yml|php|php2|php3|php4|php5|phar|phtml|pl|py|cgi|twig|sh|bat)$
      @denied_user_scripts path_regexp (?i)^/user/.*\.(txt|md|json|yaml|yml|php|php2|php3|php4|php5|phar|phtml|pl|py|cgi|twig|sh|bat)$
      @denied_root_files path_regexp (?i)^/(LICENSE\.txt|composer\.lock|composer\.json|nginx\.conf|web\.config|htaccess\.txt)$
      @denied_markdown_files {
        path_regexp (?i)\.md$
        file
      }
      @denied_dotfiles {
        path_regexp (?i)(^|/)\.
        not path_regexp ^/\.well-known(/[^./][^/]*)+$
      }
      @immutable path_regexp (?i)/_app/immutable/

      route {
        respond @denied_dirs 403
        respond @denied_user_config 403
        respond @denied_user_accounts 403
        respond @denied_user_data 403
        respond @denied_cache_scripts 403
        respond @denied_system 403
        respond @denied_user_scripts 403
        respond @denied_root_files 403
        respond @denied_markdown_files 403
        respond @denied_dotfiles 403

        try_files {path} {path}/ /index.php?_url={uri}&{query}
        header @immutable Cache-Control "public, max-age=31536000, immutable"
        php_fastcgi unix/${config.services.phpfpm.pools.caddy.socket}
        file_server
      }
    '';
    virtualHosts."www.lorenzjoerg.de".extraConfig = ''
      redir https://lorenzjoerg.de{uri}
    '';
  };

  networking.firewall.enable = true;
  networking.firewall.allowedTCPPorts = [
    22
    80
    443
  ];

  ###############
  # PHP-FPM
  ###############
  services.phpfpm.pools.caddy = {
    user = "grav";
    group = "grav";
    settings = {
      "listen.owner" = "grav";
      "listen.group" = config.services.caddy.group;
      "listen.mode" = "0660";
      "pm" = "dynamic";
      "pm.max_children" = 32;
      "pm.max_requests" = 500;
      "pm.start_servers" = 2;
      "pm.min_spare_servers" = 2;
      "pm.max_spare_servers" = 5;
      "php_admin_value[error_log]" = "stderr";
      "php_admin_flag[log_errors]" = true;
      "catch_workers_output" = true;
    };
    phpEnv."PATH" = lib.makeBinPath [ pkgs.php ];
  };

  # Files and directories created by Grav must remain readable by Caddy
  # (through the shared grav group) without being group-writable.
  systemd.services.phpfpm-caddy.serviceConfig.UMask = lib.mkForce "0027";

  # /var/www/grav is deployed outside Nix and Grav needs write access to its
  # state. Caddy reads the tree as a supplementary member of `grav`, with no
  # write permission on existing files.
  system.activationScripts.gravOwnership = {
    deps = [ "users" ];
    text = ''
      if [ -d /var/www/grav ]; then
        ${pkgs.coreutils}/bin/chown -R grav:grav /var/www/grav
        ${pkgs.coreutils}/bin/chmod -R u=rwX,g=rX,o= /var/www/grav
      fi
    '';
  };

  # Copy the NixOS configuration file and link it from the resulting system
  # (/run/current-system/configuration.nix). This is useful in case you
  # accidentally delete configuration.nix.
  # system.copySystemConfiguration = true;

  # This option defines the first version of NixOS you have installed on this particular machine,
  # and is used to maintain compatibility with application data (e.g. databases) created on older NixOS versions.
  #
  # Most users should NEVER change this value after the initial install, for any reason,
  # even if you've upgraded your system to a new NixOS release.
  #
  # This value does NOT affect the Nixpkgs version your packages and OS are pulled from,
  # so changing it will NOT upgrade your system - see https://nixos.org/manual/nixos/stable/#sec-upgrading for how
  # to actually do that.
  #
  # This value being lower than the current NixOS release does NOT mean your system is
  # out of date, out of support, or vulnerable.
  #
  # Do NOT change this value unless you have manually inspected all the changes it would make to your configuration,
  # and migrated your data accordingly.
  #
  # For more information, see `man configuration.nix` or https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion .
  system.stateVersion = "24.05"; # Did you read the comment?
}
