{ ... }:
{
  # Plain HTTP reverse proxy for the Pi's web interfaces. Public ports:
  #   :80   static landing page
  #   :8124 Home Assistant   -> 127.0.0.1:8123
  #   :3000 AdGuard Home UI  -> 127.0.0.1:3001
  services.nginx = {
    enable = true;
    recommendedProxySettings = true;

    virtualHosts = {
      "landing" = {
        listen = [
          {
            addr = "0.0.0.0";
            port = 80;
          }
        ];
        locations."/" = {
          root = ./landing;
          index = "index.html";
          tryFiles = "$uri $uri/ =404";
        };
      };

      "home-assistant" = {
        listen = [
          {
            addr = "0.0.0.0";
            port = 8124;
          }
        ];
        locations."/" = {
          proxyPass = "http://127.0.0.1:8123";
          proxyWebsockets = true;
          extraConfig = ''
            proxy_buffering off;
          '';
        };
      };

      "adguard-home" = {
        listen = [
          {
            addr = "0.0.0.0";
            port = 3000;
          }
        ];
        locations."/" = {
          proxyPass = "http://127.0.0.1:3001";
          proxyWebsockets = true;
          extraConfig = ''
            proxy_buffering off;
          '';
        };
      };
    };
  };
}
