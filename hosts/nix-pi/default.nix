# Edi this configuration file to define what should be installed on
# your system. Help is available in the configuration.nix(5) man page, on
# https://search.nixos.org/options and in the NixOS manual (`nixos-help`).

{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    ./landing.nix
    ../../modules/common.nix
    ../../modules/sops.nix
  ];

  # Use the extlinux boot loader. (NixOS wants to enable GRUB by default)
  boot.loader.grub.enable = false;
  # Enables the generation of /boot/extlinux/extlinux.conf
  boot.loader.generic-extlinux-compatible.enable = true;

  # The 26.11 linux-rpi vendor kernel currently fails to build because
  # nixpkgs 26.11 lacks the tools_128bit_types patch. Use the cached mainline
  # 6.18 kernel until the Raspberry Pi vendor kernel is fixed.
  boot.kernelPackages = lib.mkForce pkgs.linuxPackages;

  # The Pi has 1.8 GiB RAM. A swap file prevents the Nix evaluator/build from
  # being OOM-killed, and max-jobs=1 limits local build memory. Remote builds
  # still use the builder's own parallelism.
  swapDevices = [
    {
      device = "/swapfile";
      size = 4096;
    }
  ];
  nix.settings.max-jobs = 1;

  networking = {
    hostName = "nix-pi"; # Define your hostname.
    extraHosts = ''
      		10.10.10.25 nix
      	'';
    # Pick only one of the below networking options.
    wireless.enable = false; # Enables wireless support via wpa_supplicant.
    #networkmanager.enable = true;  # Easiest to use and most distros use this by default.

    interfaces.end0 = {
      ipv4.addresses = [
        {
          address = "10.10.10.74";
          prefixLength = 24;
        }
      ];
    };
    defaultGateway = {
      address = "10.10.10.1";
      interface = "end0";
    };

    # Open ports in the firewall.
    firewall = {
      enable = true;
      allowedTCPPorts = [
        53 # adguard dns
        80 # nginx landing page
        3000 # adguard web ui via nginx
        8124 # home assistant via nginx
      ];
      allowedUDPPorts = [
        53 # adguard dns
      ];
    };
  };

  # Set your time zone.
  time.timeZone = "Europe/Berlin";

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";
  console = {
    font = "Lat2-Terminus16";
    keyMap = "de";
    # useXkbConfig = true; # use xkb.options in tty.
  };

  # Configure keymap in X11
  # services.xserver.xkb.layout = "de";
  # services.xserver.xkb.options = "eurosign:e,caps:escape";

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.ben = {
    isNormalUser = true;
    extraGroups = [ "wheel" ]; # Enable ‘sudo’ for the user.
    shell = pkgs.fish;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHayUPsznsg3sdyPbcVrPOtbjX+Fgw6Jga6PAjRDvkuc bnlrnz@gmail.com" # nix
      ''from="10.10.11.200" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN0jGwF1wByZm58XDg8NABzwssYN8PWiSi7aw62Mm0lW bnlrnz@gmail.com'' # nix-vps
      ''from="10.10.11.200" ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVA5jK/2wHW9MisV5a1GPH0iE/rOQyBfjN+4D2JiRQIpn1t5PFGisSYZB73fG9jTlQCej/MasgyFKqOBYmTSFXleuNgkX5S2xJ0GdOZiv8WK2yuAX1O8UBV0InJInoMx75l8YvMlHQ3I/G4YUL5qQfkn4C6OVEbgRsRsEz34OIOOkZpY3qQV90QS7BdTvCEhgM6RsiZHbBSER7VTJfbRIqTIStBaMYqjUa/LXnsByLj7MGFfPDc2Ldmv2BVuKpDAOKgKntimnzhkWwAC3TafhRDY6tNnfFEQlOYfiasLenXlBY4T4WkW4lvePv2pzbfI3WRNPpDF0DmrAvAajfH95D9ZijNPJ+u+Qf4iP/Qv0lYMPWznhs9Sz2yOnGbyuxBvUbTc01Aqk4H6NovsxRTW4ZGVVHa5fkNradCkBhg1zSStYxDm/BTKdJWOLQ36cak2woc92ZWyte7TTGCRslu+qMqWEwFjNtTQvjrpQTPzCwq1ND6iaQtiV5CacdjfLNdaKqxTHcxpAxgg4tFUksORckR0gOLf9M/3mbhfGfG2A6e4UVEprvY3KZoZWWcChQ2qvQKbhCmKQecQsLFJc+Y3BzWwwDrafgeGxbNjaZlSz3a7HD/5KPqVASmLmeTxf0ikvwsGP6DGuxTBKwj5XSF0zK0zndrU5K6d/1Le9KQrQt9ADGnKVeTLBwxUW0BP4owxWS0Br+HHyt671RZCETNr1aBzppmvpx9skgtbk01UKThSsaf7r/s4mRLLPAvVF3Feu0wpda12Vjx1uaaRNLpLF0WicUlJWIGRaWo2BbLTo+gWS2S73idue1L/DDQNkLRr0bZ9d+88cUO/Ej1Fm3wKc+wshAyvdSiCI+BJMplHAjTKA97YT9dH6xIgNQILatD7YhR0VFmhbujl1+z6cJnOR/fg/PP0b4MU88yYtHcE9z93ThEbFHwudlmzZbv+DP1U09uHVY75fo29CZMteXur+RKqztaYVef9GJgBftZ0b4AURoxCz9bmhrg66qZ38P85OhT4H+et5Qb2MQE6faAGybjccDSIec4gL00kVlYN49kGjaEpHZEWF1E2/Z/wXkPgMTAAojctpDohJBP0ObXAAlvlgbCKYjhdoSXpo5HGfwrxmEQB3thlDbsUP8dUT8exvEOdrsnrEb5O2xiLEKgOgIqaKPNSlb+kKxBIHjvU3ZjIZdxdwJQYpabmwxIJcB2aBQML/YO8jRhlSqIuzyJY1TqpqihxSNqoCLMsJK7sGARjwZvoZTs0gCWb+H0zrjqXvo+nyOgY3Pj9fwX7mvCbD7m0WunOcAPDpZbr9pxIJ85ORt0S3WWS2o2XLnKcEkDXJFNPATASdqrHLSQ5iKNJcdNaE/UnfSFhqkr4njF2wn7Ji0k8BFphlpp8VDTIhB8f2wa5MnCYi8RYe+y7NmjFQgKZhZDBtJ/q2C+RJBCL5otLjXv/K/LcUQ/3sP1twxMa6pilomaqUrgrLhSlOwZwozeicekgFecmigJN9FdsgL2h8VcEH12/G1eic/Q3VQtP2P1EoLj5kWHlYUOate0wi5LYz6wC96fUfnyVIjoKcv990wD0zje0bC7mTSew8hbT/LiCuZXEoqVac5OUHAz6Op+nmxHA2MQBEkVCiQMGl/kHO1kchdQZLiy7v8bKkGe5bDL+wqWREAZdxiWRFvI8GdVtcXSRAnurlbpbCj3cUSAW9C41gafY/x7lsWT1mDrcTuyNkfvezg2Xumx/Ppy994PrB+9dDfBGhJ2oquCYxGpxrCMJ5VrWJbg0bdH3fIXuGjd ben@nix-vps'' # nix-vps (hybrid)
      ''ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVAIcMbyKLjRv4kFWvQaG6rqMwB0EFvWmqUAlpM55+Ccy8lQpbkE9eXspoEDviJNJeU28ysXPOAXpbGVs7aSWEiJaNQ+/zfXRwzV4YK5161vGfeZEiHWIpBBQ5+GMf3ASS0qpeVdRy6e3tJrjD87E0qKs86O1nG1C/PJzdPUt/4A8U/7tmF/vvlUxNH7+WNODyXqgltZ4+SEz5sb6604IsCuJ5W4vG9EFlEPJgtIbw0/fceDSgYs28fPQphnVQhACIj1ZIwsCp7JmVga+V0pjUjhEk5erL/rKFDgSN+2mPj1JbrTEBHf/59WxlVqtelMn9Lc2emdAdKi4ek5YaLuNYWuluSiRq2Ii7NTj4v4wGUUUjha4FZ00sh8BhfXFH2mN0gVAzWY1M+YbwaKiRwhpz0U3lTjRuw2UWkBMcwvdxBY5muJIb/XwdtWA7nuJYzQt91JA0IO3wmsySZY9O6kG49/+USlzOR/UX8oTudl26Vi8mo1dPC4kL8zIYCB/PzaZhJQKQazxy3e3yOOhEZxq4UupFdkySGhpVPko1/jHwa6UOom/q07luag2krBbD0d1Yj6hQTaAr7O5hiEnNgHv9n/ZWuR16H912ENG+KlG8XUfVOET8fv91elkV8qQIB+GIcCykL5OWOt9uqNvY95tY4MwP+bCEnUduHQ+oQZAY59wTMxclzCECJYw1kBPNXucMAmmFkHRoXZAMb+gnYJKW0Fs6vIXJDQmlWxp90f4XHia0QJH0Nzz4nG1FHfP4cRVEoKOw20ekh7TVQTP5mxXQGTAetOvaT4WKpauufQexc8gNOcdMnJv7gVA2PlBfpPk+BFegBHCmLCQxMFVQ0GLgDeC3Gjy01wpQO3F4AZBK1kCq195VC3ybKzkw6EklXmW09PzddYYlbF8D3JbeZWaPKojgTFERePEl+HQaOcJqriKcz7GCnjLPHXX98/8iqVVEM/PXiUBL4M0m/nkQeteslEVj5wKpvQPKrXe0gat945LDDf4IejUawNdXLtJ3UycxlX1hCaaTqE7faGM5IkdfEp0zqir6XI+SfXRSyPQ36kPcUyGMVTlfbhfRH0vDtHjMc5RoPc6OF0sb9td6QrWxS2Ke8/AgWXUIBr3dAKyaw8WlIL50AaVkG0a6LlBXXGqtnTUGFuCqO7WBLrjDiwAXvZG0Flxk3+ovX0Spq3IufLYQYmvHCxGzWKrHkThARf/8Lx2ds/oUEW3qnvwqrioYFW+WrabhcVX6+8m/22CFvpariKZnzCOIsh6j6dv3/JUOmYlg/nuUuqB8iy62nYehWUrhqIddZoEMwcISZTF9X189Nws8SDKoqJHntuKGBtTEB3xnkZxCnvDauYI3IE6gHwVWQASn+538wqdJekL/eKjOq2qpbdd3J9pZFeaPQU2Fpuqg2bvSfLcS0TJjKXvDTp8ySMnrbH+wwD5gsonXSGcQ0G7iYVBKm2D4VCQCC8NeRJ8oevvCPuzDOfuVxmkUU/ABUahcmiV500SqLMh6/dRykp0lE9Yt1LZq/Q36KWAQcOijlQPnhV+5xnfCnkPqR6kIw8dgcOF6UWbgg4OxoJVyyB8Z+O26G5LekaYAIqwUVFicT2vZDS+0qXrHyRhQA6msS3pFx0K2e+jKacc/5s1CTrbNf5p7/nmF8qIzCzTXo8Hg/Gx8m6xPI1rUHD+Hi2HvR+JMIhu4/diLu7bACFQtIxhb6JaMYD4QLhNA9FRdddX7W4PeSEH2FskxOOJR7D8vEAf+3qQX7GHLJUiLlLTY+o5a4V4ndu0mhf0IESrzM ben@nix'' # nix (hybrid)
    ];
  };

  users.defaultUserShell = pkgs.fish;

  programs.fish.enable = true;

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    vim # Do not forget to add an editor to edit configuration.nix! The Nano editor is also installed by default.
    wget
    neovim
    fish
    git
    eza
    dust
    bat
    zellij
  ];

  # Enable the OpenSSH daemon.
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  # adguard home setup
  services.adguardhome = {
    enable = true;
    openFirewall = false; # nginx proxies the web UI; DNS 53 is opened above
    allowDHCP = true;
    # Listen on loopback only; nginx serves the web UI on :3000.
    settings.http.address = "127.0.0.1:3001";
  };

  nixpkgs.config.permittedInsecurePackages = [
    "openssl-1.1.1w"
  ];

  services.home-assistant = {
    enable = true;
    package = pkgs.unstable.home-assistant;
    extraComponents = [
      # Components required to complete the onboarding
      "esphome"
      "met"
      "radio_browser"
      "homematicip_cloud"
      "roborock"
    ];
    #customComponents = [
    #	pkgs.home-assistant-component-tests.homematicip_cloud
    #    ];
    config = {
      # Includes dependencies for a basic setup
      # https://www.home-assistant.io/integrations/default_config/
      default_config = { };
      # HTTP bind settings are managed by Home Assistant in .storage/http
      # since 2026.12; nginx proxies the default :8123 on :8124.
    };
  };

  nix.distributedBuilds = true;
  # NixOS 26.05 generates /etc/nix/machines but no longer sets `builders`
  # automatically, so point Nix at the machine file explicitly.
  nix.settings.builders = "@/etc/nix/machines";
  nix.buildMachines = [
    {
      hostName = "10.10.10.208";
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      sshUser = "builder";
      sshKey = "/root/.ssh/id_builder";
      maxJobs = 4;
      speedFactor = 4;
      supportedFeatures = [
        "nixos-test"
        "benchmark"
        "big-parallel"
        "kvm"
      ];
    }
  ];

  programs.ssh.extraConfig = ''
    Host 10.10.10.208
      Port 22
      User builder
      IdentitiesOnly yes
      IdentityFile /root/.ssh/id_builder
  '';

  # wireguard
  sops.defaultSopsFile = ../../secrets/nix-pi.yaml;
  sops.age.keyFile = "/var/lib/sops-nix/pq-age-key.txt";
  sops.age.sshKeyPaths = lib.mkForce [ ];
  sops.secrets."wireguard/pi_private" = { };

  networking.wg-quick.interfaces.wg0 = {
    address = [ "10.10.11.201/24" ];
    privateKeyFile = config.sops.secrets."wireguard/pi_private".path;
    peers = [
      {
        # vps
        publicKey = "fzWcwGSJfsJYW6Xx/gVKB28B57Wdg9sSYrwlqV+D/F4=";
        endpoint = "b3lo.de:51820";
        allowedIPs = [ "10.10.11.0/24" ];
        persistentKeepalive = 25;
      }
    ];
  };

  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

  # Enable IP forwarding and NAT
  networking.nat.enable = true;
  networking.nat.internalInterfaces = [ "wg0" ];
  networking.nat.externalInterface = "end0"; # adjust to your Pi's external interface

  networking.firewall.checkReversePath = false;
  networking.firewall.extraCommands = ''
    iptables -A FORWARD -i wg0 -o end0 -j ACCEPT
    iptables -A FORWARD -i end0 -o wg0 -j ACCEPT
    iptables -A FORWARD -m state --state ESTABLISHED,RELATED -j ACCEPT
    iptables -A FORWARD -i wg0 -p icmp -j ACCEPT
  '';

  # Copy the NixOS configuration file and link it from the resulting system
  # (/run/current-system/configuration.nix). This is useful in case you
  # accidentally delete configuration.nix.
  # system.copySystemConfiguration = true;

  # This option defines the first version of NixOS you have installed on this particular machine,
  # and is used to maintain compatibility with application data (e.g. databases) created on older NixOS versions.
  #
  # Most users should NEVER change this value after the initial install, for any reason,
  # even if you've upgraded your system to a new NixOS release.
  #
  # This value does NOT affect the Nixpkgs version your packages and OS are pulled from,
  # so changing it will NOT upgrade your system - see https://nixos.org/manual/nixos/stable/#sec-upgrading for how
  # to actually do that.
  #
  # This value being lower than the current NixOS release does NOT mean your system is
  # out of date, out of support, or vulnerable.
  #
  # Do NOT change this value unless you have manually inspected all the changes it would make to your configuration,
  # and migrated your data accordingly.
  #
  # For more information, see `man configuration.nix` or https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion .
  system.stateVersion = "24.11"; # Did you read the comment?

}
