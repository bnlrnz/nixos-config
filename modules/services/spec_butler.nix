{ inputs, pkgs, ... }:
{
  imports = [ inputs.spec-butler.nixosModules.default ];

  services.spec-butler = {
    enable = true;
    dataDir = "/var/lib/spec-butler";
    port = 8090;

    # On-demand fetches from the butler UI use this downloader. The weekly
    # update timer stays disabled; the hub can drive regular updates later.
    updates.downloader = "${inputs.spec-downloader}/spec_downloader.py";
    updates.releases = [
      "i"
      "j"
      "k"
    ];
    extraPackages = [ pkgs.libreoffice ];

    # Put 3GPP PDFs into /var/lib/spec-butler/static and they are picked up by
    # the directory watcher.
  };

  services.caddy.virtualHosts."butler.b3lo.de".extraConfig = ''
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
    reverse_proxy http://127.0.0.1:8090
  '';
}
