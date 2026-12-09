{
  config,
  pkgs,
  inputs,
  ...
}:
let
  pythonEnv = pkgs.python313.withPackages (
    ps: with ps; [
      flask
      flask-cors
      gunicorn
      pandas
      markdown
      openpyxl
      pathlib2
      requests
      tkinter
      # fastmcp is broken with mcp 2.x in nixpkgs 26.11; the Flask service
      # does not import it. Add it back once fastmcp supports mcp 2.x.
    ]
  );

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
  # The SCAS Browser reads the canonical database maintained by 3gpp-hub.
  users.users.caddy.extraGroups = [ "3gpp-hub" ];

  # Seed the canonical database once so the viewer works before the first
  # daily SCAS run. C only copies when the destination is missing.
  systemd.tmpfiles.rules = [
    "d ${hubState}/scas 0750 3gpp-hub 3gpp-hub -"
    "C ${hubState}/scas/scas.db 0640 3gpp-hub 3gpp-hub - ${scasSrc}/scas.db"
  ];

  systemd.services.sa3_document_manager = {
    description = "Flask app deployed with gunicorn";
    after = [ "network.target" ];
    wantedBy = [ "multi-user.target" ];

    serviceConfig = {
      ExecStart = "${pythonEnv}/bin/gunicorn --workers 3 --bind unix:/var/www/sa3_document_manager/sa3_document_manager.sock wsgi:app";
      WorkingDirectory = "/var/www/sa3_document_manager";
      User = "caddy"; # Replace with the user that should run the service
      Group = "caddy"; # Replace with the group that should run the service
      Restart = "always";
    };
  };
  services.caddy.virtualHosts."sa3.b3lo.de".extraConfig = ''
    header / {
      Strict-Transport-Security "max-age=31536000;"
        X-XSS-Protection "1; mode=block"
        X-Content-Type-Options "nosniff"
        X-Frame-Options "DENY"
    }
    reverse_proxy unix//var/www/sa3_document_manager/sa3_document_manager.sock
  '';

  systemd.services.scas_browser = {
    description = "SCAS Browser Flask app deployed with gunicorn";
    after = [ "network.target" ];
    wantedBy = [ "multi-user.target" ];

    serviceConfig = {
      ExecStart = "${scasPythonEnv}/bin/gunicorn --workers 3 --chdir ${scasSrc} --bind unix:/run/scas_browser/scas_browser.sock wsgi:app";
      WorkingDirectory = "${scasSrc}";
      RuntimeDirectory = "scas_browser";
      User = "caddy";
      Group = "caddy";
      Restart = "always";
      Environment = [
        "SCAS_DB=${hubState}/scas/scas.db"
        "SCAS_UPDATE_LOG=${hubState}/scas/update.log"
      ];
    };
  };
  services.caddy.virtualHosts."scas.b3lo.de".extraConfig = ''
    header / {
      Strict-Transport-Security "max-age=31536000;"
        X-XSS-Protection "1; mode=block"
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
