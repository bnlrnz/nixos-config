{
  config,
  inputs,
  pkgs,
  ...
}:
let
  processor =
    inputs.scas-doc-processor.packages.${pkgs.stdenv.hostPlatform.system}.default;
in
{
  imports = [ inputs.hub.nixosModules.default ];

  services."3gpp-hub" = {
    enable = true;
    port = 8091;

    apps = [
      {
        name = "Spec Butler";
        url = "https://butler.b3lo.de";
        description = "Search the 3GPP specification PDF archive";
      }
      {
        name = "SCAS Browser";
        url = "https://scas.b3lo.de";
        description = "Browse SCAS test cases and compare editions";
      }
      {
        name = "SA3 Document Manager";
        url = "https://sa3.b3lo.de";
        description = "Filter meeting documents and build contribution tables";
      }
    ];

    # The SCAS pipeline needs the downloader, the doc processor, LibreOffice,
    # pandoc, and python3 for the processor's text_extr.py subprocess.
    extraPackages = [
      pkgs.pandoc
      pkgs.libreoffice
      pkgs.python3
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

  services.caddy.virtualHosts."hub.b3lo.de".extraConfig = ''
    header / {
      Strict-Transport-Security "max-age=31536000;"
        X-XSS-Protection "1; mode=block"
        X-Content-Type-Options "nosniff"
        X-Frame-Options "DENY"
    }
    basic_auth {
      butler $2a$14$NUtA09hKyUAQQRgLwEd7werlrqB4jL/bwPAkco7YZGVI66uts0zkq
    }
    reverse_proxy http://127.0.0.1:8091
  '';
}
