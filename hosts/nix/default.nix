# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{
  config,
  pkgs,
  lib,
  ...
}:
{
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    ../../modules/common.nix
    ../../modules/unfree.nix
    ../../modules/desktop.nix
    ../../modules/packages/desktop.nix
    ../../modules/steam.nix
    ../../modules/pwn.nix
    #../../modules/k3s.nix
    #../../modules/podman.nix
    ../../modules/ai.nix
    ../../modules/temis.nix
    ../../modules/sops.nix
  ];

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Limit generations
  boot.loader.systemd-boot.configurationLimit = 10;

  # Boot menu waits 5s by default; 1s is enough to pick an older generation if
  # needed (hold a key to stay in the menu).
  boot.loader.timeout = 1;

  # optimise store
  nix.optimise.automatic = true;
  nix.optimise.dates = [ "12:15" ];

  # Enable networking
  networking.hostName = "nix";
  networking.networkmanager.enable = true;
  networking.nameservers = [
    "1.1.1.1"
    "9.9.9.9"
    "8.8.8.8"
  ];
  services.resolved.enable = true;
  networking.firewall = {
    enable = true;
    checkReversePath = "loose";
    allowedTCPPorts = [
      22 # SSH for pi
    ];
  };

  # Set your time zone.
  time.timeZone = "Europe/Berlin";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_GB.UTF-8";

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "de_DE.UTF-8";
    LC_IDENTIFICATION = "de_DE.UTF-8";
    LC_MEASUREMENT = "de_DE.UTF-8";
    LC_MONETARY = "de_DE.UTF-8";
    LC_NAME = "de_DE.UTF-8";
    LC_NUMERIC = "de_DE.UTF-8";
    LC_PAPER = "de_DE.UTF-8";
    LC_TELEPHONE = "de_DE.UTF-8";
    LC_TIME = "de_DE.UTF-8";
  };

  # Configure keymap in X1133, 5, 207, 22, 60, 31, 58, 15, 244
  services.xserver = {
    xkb.layout = "de";
    xkb.variant = "";
  };

  # Configure console keymap
  console.keyMap = "de";

  # autologin user
  services.getty.autologinUser = "ben";

  # allow users to build packages
  nix.settings.allowed-users = [
    "@wheel"
    "ben"
  ];

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.ben = {
    isNormalUser = true;
    description = "ben";
    extraGroups = [
      "networkmanager"
      "wheel"
      "audio"
      "wireshark"
      "tcpreplay"
      "gamemode"
      "pcap"
      "wireguard"
      "fuse"
    ];
    packages = with pkgs; [ ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEW9qZFCKGCpA2zdenkTixG5OFggPn3+tOeWFvn7vITQ ben@nix-pi"
      "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVAX8r6Y7a1ZZ3UmstvWTy+2Rwt1sE9i4++nQI2xMDYZA54o6j9HRXhML9XKagdHRGs7qbRT6KyNhO4bdXaKks5UpsPo/l5QuiByhlasGUFoIQKyHGRMlPMqxMgkBl/7yQ0I+R3C/D7EL8RTJ1M1ZU5P2kA3RKVgMtzIZP8ZmKa2MKS8+spxsWgDFUiFDagwLJAL0sXhVIXomd7PHGbuJsp+yMmVpBRCwIucogWMrL6drxwPSt7+BsCUZMG66E9iUqCnI7LFMhriSdukUjsPi6tmNVT9+u6FOnnC8hdJL4Brpoqg8IoQmNiWrnYe7YbxraTPtF1toTHOcbRZNOJ7T+yvBwZlSAcDgc4LdJJMlQHp38HcI0pbbptlTWb4P77HT7Tu8TMdxVzq9Zx/7Vu5ioX2uDa9bGBLddr5n0x5cpJ/TfbdlQtFuyyyL7gm0wF3otzk8RKoMd831aIHqDuWvDb5hwUgZzqHuZhUtmeZaZFij4be7VTrkTwjzNApa1lyY8l/I5SbO9O1cw1y6PjwHgzUYka+VEk9rkl+GT/BHHOzKrWs3hADIQG9LvY8PwANfGnSo6sVRLut5o0dJPZgsm1DVxSqX0I1m3cpwXd/upMqB4ZCUjhLCUFja0GD8SE+KQTWjnTVQDCWT8FckdP+lfezIeX5pXXBBtps4m34edNIXpYY5iPZiVQwARiO/u+ZWlLmQmPt1byg5eoK/MiaC7dolPcMODBYs8PU1tSppz8R4nG1ZcigBOPX+OuWRi5jxg2yTzvLx7RO+V1OLUK/M7sdYxLBRqkEQt3iafu0eIwIb0PFAckFJ4bnpUmfNfgZg0BI6VOgjNjwwkcajfb/sx+zxhEvjuN9KFZrhjte62eyMssR/nlPwn/dLWZ3ycWHiyLHo5nF5+TnRsOf57LJHNWHKph8R/xusQrXEQuQg+fD3IrsV1zxzCz+SCjfFmtVE2iHtIzd9nykRrRza0bui0mvXEAXvT6q5kgDsXegTmCjViS6kPaJLqxZ1XwPuUfBPOKE6U84HJ2wmUqyKMgkwWgIFCQhxG7PerMle0qdSlnWsPrFnVCCbWI6KzS/kRckMijexlsbb8n4fMx51WdGMHyACuT4vzrGdKBpADC9KuTr3V5a37VHSfm6ou/5oEYKx2rjYdHE0sz7qmSbjCFp/0gXZ+bYIi9kmFO4qskbdfwMGnpRsWv4Pt+u+fqGQAbGZWkI+ZONmy0Clw0crqnaFCUEV5LbwUsgnqIF7xsC+BRK/0So3NG0RCN7Sx2/GBJcg0hQYCrKkaMBI0Sd2pAUvYA3Bljpnd3VGToIhCdONZG+RMV2wXfyA98p/3lFHeDgmBkG7kUlKuqXCRR4qnZ87bX+WtBqiEr8/8gx7RH2XPLy7mJG1I/qxz+qM0yqXhFeSYHt9LIcdDR7udvPmcoHPTyI5JVWHmvFBN1Vma6Oz8ebBEQp+tpgE/NCyN7+2ayz6CCJTLqrcOZTDwRdhGSTBntd1LZKq7xVvA2AsiLoQxhVvFt8xHUnemyrZx/6WpYb4lund1nWRG+JqPUnJXphdl2Z9L0pNLZKvfmiPfaN6OpQg9vvBlmPjrPxgraDzqNEsAMtroOc51/Si2HJaSHDoJwgudbQ2AwTyLuOSMKlgbCOhziGGn3+98A6NFDA6YMc4EvfV2rOcm4cKL/K1+91zqbhJsfQV20jqFEbhAE6z2Qqnp/Hoz/wCz0grj2KphwztSi2GFtkLfZpubkAI5IlFsFjoPDx8qawcPe4ApvYMzRLOtPA58v6klwuQmxBTlRUtgA ben@nix-pi"
    ];
    shell = pkgs.fish;
  };
  users.defaultUserShell = pkgs.fish;

  users.users.builder = {
    description = "builder for raspi";
    isSystemUser = true;
    createHome = false;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIC5gryOW0u3DjD5tyg08rTt1VK12yJ9aRoI19SumzVN9 root@nix-pi"
    ];
    group = "builder";
    uid = 500;
    shell = pkgs.bash;
  };

  users.groups.builder = {
    gid = 500;
  };

  nix.settings.trusted-users = [ "builder" ];

  security.wrappers.tcpreplay = {
    source = "${pkgs.tcpreplay}/bin/tcpreplay";
    capabilities = "cap_net_raw,cap_net_admin+eip";
    owner = "root";
    group = "tcpreplay";
    permissions = "u+rx,g+x";
  };

  # for raspi remote builds
  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];
  nix.settings.extra-platforms = config.boot.binfmt.emulatedSystems;
  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
    settings.KbdInteractiveAuthentication = false;
    # IPv4 only: no IPv6 listener, so the firewall's port-22 rule cannot be
    # reached from the globally routable IPv6 address.
    settings.AddressFamily = "inet";
  };

  #virtualisation.virtualbox.host.enable = true;
  #virtualisation.virtualbox.host.enableKvm = true;
  #virtualisation.virtualbox.host.addNetworkInterface = false;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  sops.defaultSopsFile = ../../secrets/nix.yaml;
  sops.age.keyFile = "/var/lib/sops-nix/pq-age-key.txt";
  sops.age.sshKeyPaths = lib.mkForce [ ];

  system.stateVersion = "23.11"; # Did you read the comment?

}
