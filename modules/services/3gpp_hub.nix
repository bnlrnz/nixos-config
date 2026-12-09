{ inputs, ... }:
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

    # No scheduled updates yet: the SCAS job needs spec_downloader.py and
    # zip2database.py on the host, and Spec Butler keeps its own weekly timer
    # in modules/services/spec_butler.nix.
    daily.enable = false;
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
