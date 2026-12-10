{
  config,
  pkgs,
  inputs,
  ...
}:
let
  sa3Pkg = inputs.sa3-document-manager.packages.${pkgs.stdenv.hostPlatform.system}.default;

  # SCAS Browser follows the upstream main branch via the scas_browser flake
  # input. The source tree (including the generated scas.db) is read-only in
  # the store, so gunicorn's socket lives in /run instead.
  scasSrc = inputs.scas_browser;
  hubState = config.services."3gpp-hub".stateDir;
  scasPythonEnv = pkgs.python314.withPackages (
    ps: with ps; [
      flask
      markdown
      gunicorn
    ]
  );

in
{
  # Dedicated users so a Flask/gunicorn compromise does not inherit the
  # caddy identity (TLS private keys, SnappyMail data, ...). The SCAS
  # Browser reads the canonical database maintained by 3gpp-hub, hence the
  # supplementary group. The SA3 checkout under /var/www stays caddy-owned
  # (deployed/updated outside NixOS); the service only needs to read it,
  # plus group-caddy write where the checkout grants it.
  users.users.sa3 = {
    isSystemUser = true;
    group = "sa3";
    extraGroups = [ "caddy" ];
  };
  users.groups.sa3 = { };

  users.users.scas = {
    isSystemUser = true;
    group = "scas";
    extraGroups = [ "3gpp-hub" ];
  };
  users.groups.scas = { };

  # Seed the canonical database once so the viewer works before the first
  # daily SCAS run. C only copies when the destination is missing.
  systemd.tmpfiles.rules = [
    "d /var/www/sa3_document_manager 0755 caddy caddy -"
    "d ${hubState}/scas 0750 3gpp-hub 3gpp-hub -"
    "C ${hubState}/scas/scas.db 0640 3gpp-hub 3gpp-hub - ${scasSrc}/scas.db"
  ];

  systemd.services.sa3_document_manager = {
    description = "Flask app deployed with gunicorn";
    after = [ "network.target" ];
    wantedBy = [ "multi-user.target" ];

    serviceConfig = {
      ExecStart = "${sa3Pkg}/bin/sa3-document-manager --workers 3 --bind unix:/run/sa3_document_manager/sa3_document_manager.sock wsgi:app";
      WorkingDirectory = "/var/www/sa3_document_manager";
      User = "sa3";
      # Primary group caddy so the gunicorn socket is group-connectable
      # by the proxy (0770 with the umask below); others get nothing.
      Group = "caddy";
      Restart = "always";

      # Socket lives in a runtime dir; caddy needs connect access, hence
      # 0755 on the dir; socket is 0770 group-caddy via umask+Group above.
      RuntimeDirectory = "sa3_document_manager";
      RuntimeDirectoryMode = "0755";
      UMask = "0007";

      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      ReadWritePaths = [ "/var/www/sa3_document_manager" ];
      RestrictAddressFamilies = [
        "AF_UNIX"
        "AF_INET"
        "AF_INET6"
      ];
    };
  };
  services.caddy.virtualHosts."sa3.b3lo.de".extraConfig = ''
    header / {
      Strict-Transport-Security "max-age=31536000; includeSubDomains"
        X-XSS-Protection "1; mode=block"
        Referrer-Policy "strict-origin-when-cross-origin"
        Permissions-Policy "camera=(), microphone=(), geolocation=()"
        X-Content-Type-Options "nosniff"
        X-Frame-Options "DENY"
    }
    reverse_proxy unix//run/sa3_document_manager/sa3_document_manager.sock
  '';

  systemd.services.scas_browser = {
    description = "SCAS Browser Flask app deployed with gunicorn";
    after = [ "network.target" ];
    wantedBy = [ "multi-user.target" ];

    serviceConfig = {
      ExecStart = "${scasPythonEnv}/bin/gunicorn --workers 3 --chdir ${scasSrc} --bind unix:/run/scas_browser/scas_browser.sock wsgi:app";
      WorkingDirectory = "${scasSrc}";
      RuntimeDirectory = "scas_browser";
      RuntimeDirectoryMode = "0755";
      UMask = "0007";
      User = "scas";
      Group = "caddy";
      Restart = "always";

      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      RestrictAddressFamilies = [
        "AF_UNIX"
        "AF_INET"
        "AF_INET6"
      ];
      Environment = [
        "SCAS_DB=${hubState}/scas/scas.db"
        "SCAS_UPDATE_LOG=${hubState}/scas/update.log"
      ];
    };
  };
  services.caddy.virtualHosts."scas.b3lo.de".extraConfig = ''
    header / {
      Strict-Transport-Security "max-age=31536000; includeSubDomains"
        X-XSS-Protection "1; mode=block"
        Referrer-Policy "strict-origin-when-cross-origin"
        Permissions-Policy "camera=(), microphone=(), geolocation=()"
        X-Content-Type-Options "nosniff"
        X-Frame-Options "DENY"
    }
    reverse_proxy unix//run/scas_browser/scas_browser.sock
  '';

  # systemd.services.sa3_mcp = {
  #   description = "SA3 MCP Server (SSE Transport)";
  #   after = [ "network.target" "sa3_document_manager.service" ];
  #   wantedBy = [ "multi-user.target" ];
  #
  #   serviceConfig = {
  #     ExecStart = "${pythonEnv}/bin/python /var/www/sa3_document_manager/sa3_document_manager_mcp_server.py";
  #     WorkingDirectory = "/var/www/sa3_document_manager";
  #     User = "caddy";
  #     Group = "caddy";
  #     Restart = "always";
  #
  #     Environment = "API_BASE_URL=http://sa3.b3lo.de";
  #
  #     # Security hardening
  #     NoNewPrivileges = true;
  #     PrivateTmp = true;
  #     ProtectSystem = "strict";
  #     ProtectHome = true;
  #     ReadWritePaths = "/var/www/sa3_document_manager";
  #   };
  # };
  # services.caddy.virtualHosts."sa3mcp.b3lo.de".extraConfig = ''
  #   reverse_proxy http://localhost:5555
  #
  #   # CORS headers for ChatGPT
  #   header {
  #     Access-Control-Allow-Origin "*"
  #     Access-Control-Allow-Methods "GET, POST, OPTIONS"
  #     Access-Control-Allow-Headers "Content-Type"
  #   }
  # '';
}
