{ ... }:
{
  # Plain HTTP reverse proxy for the Pi's web interfaces. Public ports:
  #   :80   static landing page
  #   :8124 Home Assistant   -> 127.0.0.1:8123
  #   :3000 AdGuard Home UI  -> 127.0.0.1:3001
  services.nginx = {
    enable = true;
    # Home Assistant rejects X-Forwarded-For unless trusted_proxies is set in
    # its .storage/http, which YAML can no longer configure. Set the proxy
    # headers per vhost and omit X-Forwarded-For for Home Assistant.
    recommendedProxySettings = false;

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
            proxy_set_header Host $host;
            proxy_set_header X-Forwarded-For "";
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
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto $scheme;
            proxy_set_header X-Forwarded-Host $host;
            proxy_set_header X-Forwarded-Server $hostname;
          '';
        };
      };
    };
  };
}
