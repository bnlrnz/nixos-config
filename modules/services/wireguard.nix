{
  config,
  lib,
  pkgs,
  ...
}:
let
  wgPort = 51820;
  wsPort = 51821; # localhost only, behind caddy
  extIf = "ens18";
  tunnelDomain = "tunnel.b3lo.de";
in
{
  ################
  # wireguard
  ################
  sops.secrets."wireguard/vps_private" = { };

  networking.wg-quick.interfaces = {
    wg0 = {
      address = [
        "10.10.11.200/24"
      ];
      listenPort = wgPort;
      privateKeyFile = config.sops.secrets."wireguard/vps_private".path;
      peers = [
        {
          # raspi
          publicKey = "/jB466c9UawpjHvoJzvDpblnXcgCImlEC+NMYw5pHiE=";
          allowedIPs = [
            "10.10.11.201/32"
            "10.10.10.0/24"
          ];
          persistentKeepalive = 25;
        }
        {
          # pixel ben
          publicKey = "eBcMo1BtMV4vIfuDZ5vs9KLPtrGyHB/6vpEcKr2lq0I=";
          allowedIPs = [ "10.10.11.202/32" ];
          persistentKeepalive = 25;
        }
        {
          # macbookair
          publicKey = "3im8Bk8aXlevlFmniDrXpYPAbf7eVmR6PjPLM2cJiDM=";
          allowedIPs = [ "10.10.11.203/32" ];
          persistentKeepalive = 25;
        }
        {
          publicKey = "ck2woPX7nSSr/gwnc3jQFNw0M1DrxLEGcwnUdW1gBEQ=";
          allowedIPs = [ "10.10.11.204/32" ];
          persistentKeepalive = 25;
        }
      ];
    };
  };

  networking.firewall.allowedUDPPorts = [ wgPort ];

  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

  # Enable NAT so VPN clients use VPS public IP; need this for evading geoblocking
  networking.nat = {
    enable = true;
    externalInterface = extIf;
    internalInterfaces = [ "wg0" ];
  };

  # wg0 is NOT a trusted interface: peers only get SSH on the VPS itself
  # (below) plus forwarding to the home LAN via the raspi peer. Internet
  # egress goes through networking.nat above.
  networking.firewall.interfaces.wg0.allowedTCPPorts = [ 22 ];
  # wg-quick owns wg0; keep networkd from trying DHCP on it.
  networking.interfaces.wg0.useDHCP = false;
  networking.interfaces.wg0.ipv4.routes = [
    {
      address = "10.10.10.0";
      prefixLength = 24;
      via = "10.10.11.201";
    }
  ];

  networking.firewall.extraCommands = ''
    # WireGuard peers may reach the home LAN (10.10.10.0/24 via raspi) ...
    iptables -A FORWARD -i wg0 -o wg0 -d 10.10.10.0/24 -j ACCEPT
    # ... and return traffic of established flows. Peer-to-peer and
    # peer-to-VPS forwarding beyond SSH is dropped by the default policy.
    iptables -A FORWARD -m state --state ESTABLISHED,RELATED -j ACCEPT
  '';

  ################
  # wstunnel
  ################
  environment.systemPackages = with pkgs; [
    wstunnel
  ];

  sops.secrets."wstunnel/prefix" = { };

  # Caddy needs the prefix for its path matcher, but the generated Caddyfile
  # lives in the world-readable store. Feed it via an environment variable
  # instead: this oneshot (root, reads the sops secret) writes it to a
  # tmpfs file that the caddy unit loads with EnvironmentFile.
  systemd.services.caddy-wstunnel-env = {
    description = "Write wstunnel prefix into a caddy EnvironmentFile";
    after = [ "sops-nix.service" ];
    wants = [ "sops-nix.service" ];
    before = [ "caddy.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = pkgs.writeShellScript "caddy-wstunnel-env" ''
        umask 077
        prefix="$(${pkgs.coreutils}/bin/tr -d '\r\n' < ${
          lib.escapeShellArg config.sops.secrets."wstunnel/prefix".path
        })"
        printf 'WSTUNNEL_PREFIX=%s\n' "$prefix" > /run/caddy-wstunnel.env
        chown caddy:caddy /run/caddy-wstunnel.env
      '';
    };
  };

  systemd.services.caddy = {
    after = [ "caddy-wstunnel-env.service" ];
    wants = [ "caddy-wstunnel-env.service" ];
    serviceConfig.EnvironmentFile = [ "/run/caddy-wstunnel.env" ];
  };

  systemd.services.wstunnel-wireguard = {
    description = "wstunnel for WireGuard over WebSocket";
    after = [
      "network-online.target"
      "wg-quick-wg0.service"
    ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];

    serviceConfig = {
      Type = "simple";
      Restart = "always";
      RestartSec = 2;
      DynamicUser = true;
      NoNewPrivileges = true;

      # The upgrade-path prefix is a sops secret, handed over as a systemd
      # credential so it never lands in the Nix store or the unit file.
      LoadCredential = [ "prefix:${config.sops.secrets."wstunnel/prefix".path}" ];

      # Caddy terminates TLS. wstunnel stays local and plain HTTP/WebSocket.
      ExecStart = pkgs.writeShellScript "wstunnel-wireguard" ''
        prefix="$(${pkgs.coreutils}/bin/tr -d '\r\n' < "$CREDENTIALS_DIRECTORY/prefix")"
        exec ${pkgs.wstunnel}/bin/wstunnel server \
          ws://127.0.0.1:${toString wsPort} \
          --restrict-http-upgrade-path-prefix "$prefix" \
          --restrict-to 127.0.0.1:${toString wgPort}
      '';
    };
  };

  ################
  # caddy
  ################
  services.caddy = {
    enable = true;

    virtualHosts.${tunnelDomain}.extraConfig = ''
      @wst {
        path /{$WSTUNNEL_PREFIX}/events
        header Upgrade websocket
        header Connection *upgrade*
        method GET
      }

      handle @wst {
        reverse_proxy 127.0.0.1:51821 { }
      }

      respond "not found" 404
    '';
  };
}
