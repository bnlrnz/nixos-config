{ inputs, ... }:
{
  imports = [ inputs.spec-butler.nixosModules.default ];

  services.spec-butler = {
    enable = true;
    dataDir = "/var/lib/spec-butler";
    port = 8090;

    # Put 3GPP PDFs into /var/lib/spec-butler/static and they are picked up by
    # the directory watcher. Periodic updates stay disabled until an external
    # spec_downloader.py is available on the host.
  };

  services.caddy.virtualHosts."butler.b3lo.de".extraConfig = ''
    header / {
      Strict-Transport-Security "max-age=31536000;"
        X-XSS-Protection "1; mode=block"
        X-Content-Type-Options "nosniff"
        X-Frame-Options "DENY"
    }
    basic_auth {
      butler $2a$14$NUtA09hKyUAQQRgLwEd7werlrqB4jL/bwPAkco7YZGVI66uts0zkq
    }
    reverse_proxy http://127.0.0.1:8090
  '';
}
