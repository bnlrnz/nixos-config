{
  config,
  lib,
  pkgs,
  ...
}:
{
  services.caddy.virtualHosts."img.b3lo.de".extraConfig = ''
    header / {
      Strict-Transport-Security "max-age=31536000; includeSubDomains"
      X-Content-Type-Options "nosniff"
      X-Frame-Options "SAMEORIGIN"
      Referrer-Policy "strict-origin-when-cross-origin"
      Permissions-Policy "camera=(), microphone=(), geolocation=()"
      -X-Powered-By
    }
    request_body {
      max_size 500MB
    }
    reverse_proxy http://localhost:2283
  '';

  ###############
  # Immich
  ###############
  services.immich = {
    enable = true;
    package = pkgs.unstable.immich;
    port = 2283;
    host = "localhost";
    accelerationDevices = null;
    settings.server.externalDomain = "https://img.b3lo.de";
  };

  users.users.immich.extraGroups = [
    "video"
    "render"
  ];

  environment.systemPackages = with pkgs; [
    immich-go
  ];
}
