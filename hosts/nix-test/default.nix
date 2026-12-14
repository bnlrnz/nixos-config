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
    ../../modules/temis.nix
    ../../modules/sops.nix
  ];

  sops.defaultSopsFile = ../../secrets/nix-test.yaml;
  sops.age.keyFile = "/var/lib/sops-nix/pq-age-key.txt";
  sops.age.sshKeyPaths = lib.mkForce [ ];

  # Bootloader.
  boot.loader.grub.enable = true;
  boot.loader.grub.device = "/dev/sda";
  boot.loader.grub.useOSProber = true;

  # Limit generations
  boot.loader.grub.configurationLimit = 1;

  # automatic store optimization
  nix.optimise.automatic = true;

  # garbage collection
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  # this is broken right now because it build with an incompatible linux kernel version
  #virtualisation.virtualbox.guest.enable = true;
  systemd.services.vboxservice = {
    description = "VirtualBox Guest Service";
    wantedBy = [ "multi-user.target" ];
    after = [ "display-manager.service" ];
    serviceConfig = {
      ExecStart = "${pkgs.linuxPackages_latest.virtualboxGuestAdditions}/bin/VBoxService -v -f";
      Restart = "always";
    };
  };
  users.groups.vboxuserdev = { };

  services.udev.packages = lib.singleton (
    pkgs.writeTextFile {
      name = "virtualboxGuestAdditions";
      text = ''
        # /dev/vboxuser is necessary for VBoxClient to work
        KERNEL=="vboxuser", OWNER="root", GROUP="vboxuserdev", MODE="0660", TAG+="uaccess"

        # Allow systemd dependencies on vboxguest.
        SUBSYSTEM=="misc", KERNEL=="vboxguest", TAG+="systemd"
      '';
      destination = "/etc/udev/rules.d/70-virtualboxGuestAdditions.rules";
    }
  );
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # remove documentation
  documentation = {
    doc.enable = false;
    info.enable = false;
  };

  # Enable networking
  networking.hostName = "nix-test"; # Define your hostname.
  networking.networkmanager.enable = true;
  networking.networkmanager.wifi.powersave = false;
  # The TEMIS resolver is only reachable through the VPN. Unlike the other
  # hosts, the VPN profile's split DNS alone does not make *.temislab.de
  # resolve on nix-test, so keep 10.50.1.1 in the global resolver list (the
  # logic the legacy temis.nix used) as well.
  networking.nameservers = [
    "10.50.1.1"
    "1.1.1.1"
    "9.9.9.9"
    "8.8.8.8"
  ];
  services.resolved.enable = true;
  networking.firewall.enable = true;

  # Whether to enable captive browser, a dedicated Chrome instance to log into captive portals without messing with DNS settings.
  programs.captive-browser.enable = true;
  programs.captive-browser.interface = "enp0s3";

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

  # Configure console keymap
  console.keyMap = "de";

  services.getty.autologinUser = "belo";

  # allow users to build packages
  nix.settings.allowed-users = [
    "@wheel"
    "belo"
  ];

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.belo = {
    isNormalUser = true;
    description = "belo";
    extraGroups = [
      "networkmanager"
      "wheel"
      "audio"
      "wireshark"
      "wireguard"
      "vboxuserdev"
    ];
    packages = with pkgs; [ ];
    shell = pkgs.fish;
  };
  users.defaultUserShell = pkgs.fish;

  # allow nix flakes
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  services.libinput.enable = true;

  environment.pathsToLink = [ "/libexec" ]; # links /libexec from derivations to /run/current-system/sw

  services.xserver = {
    enable = true;
    xkb.layout = "de";
    xkb.variant = "nodeadkeys";
    windowManager.i3 = {
      enable = true;
      extraPackages = with pkgs; [
        i3status # gives you the default i3 status bar
        dex
        xss-lock
        gcr_3
      ];
    };
    desktopManager.xterm.enable = false;
    displayManager.startx.enable = true;
    updateDbusEnvironment = true;
    resolutions = [
      {
        x = 1920;
        y = 1040;
      }
    ];
    xrandrHeads = [
      {
        output = "Virtual-1";
        monitorConfig = ''
          Modeline "1920x1050_60.00"  167.25  1920 2040 2240 2560  1050 1053 1063 1089 -hsync +vsync
          Option "PreferredMode" "1920x1050_60.00"
        '';
      }
    ];
  };

  programs.i3lock = {
    enable = true; # default i3 screen locker
    package = pkgs.i3lock-color;
  };

  # kwallet needed by python keyring
  security.pam.services.i3lock.enable = true;
  security.pam.services.login.enableGnomeKeyring = true;

  # Configure XDG Desktop Portals
  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    config.common.default = "gtk";
  };

  # enable pipewire
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    wireplumber.enable = true;
  };

  # remove speechd (default for graphical nixos)
  services.speechd.enable = false;
  services.orca.enable = false;

  # automount usb
  services.devmon.enable = true;
  services.gvfs.enable = true;
  services.udisks2.enable = true;

  # enable fwupd -> fwupdmgr
  #  services.fwupd.enable = true;

  # enable fish
  programs.fish.enable = true;

  # gnome settings/themes
  #  programs.dconf.enable = true;

  # setup thunar
  programs.thunar.enable = true;
  programs.xfconf.enable = true;
  programs.thunar.plugins = with pkgs; [
    thunar-archive-plugin
    thunar-volman
  ];

  # neovim
  programs.neovim.enable = true;
  programs.neovim.defaultEditor = true;

  # for thumbnails
  services.tumbler.enable = true;

  qt.platformTheme = "lxqt";

  # enable polkit
  security.polkit.enable = true;

  # gnome keyring is needed for network manager to store VPN passwords
  services.gnome.gnome-keyring.enable = true;
  services.passSecretService.enable = true;

  systemd.user.services.polkit-gnome-authentication-agent-1 = {
    description = "polkit-gnome-authentication-agent-1";
    wantedBy = [ "graphical-session.target" ];
    wants = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
      Restart = "on-failure";
      RestartSec = 1;
    };
  };

  # Allow unfree packages
  # nixpkgs.config.allowUnfree = true;
  nixpkgs.config.allowUnfreePredicate =
    pkg:
    builtins.elem (lib.getName pkg) [
      "webex"
      "libsciter"
      "vscode"
      "corefonts"
      "vista-fonts"
    ];

  fonts = {
    packages = with pkgs; [
      nerd-fonts.jetbrains-mono
      #font-awesome
      source-han-sans
      open-sans
      #google-fonts
      corefonts
      vista-fonts
    ];
    fontconfig.defaultFonts = {
      serif = [
        "Noto Serif"
        "Source Han Serif"
      ];
      sansSerif = [
        "Open Sans"
        "Source Han Sans"
      ];
      emoji = [ "Noto Color Emoji" ];
    };
    enableDefaultPackages = true;
  };

  # shared libs
  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [
    libcxx
    libpcap
    openssl
    stdenv.cc.cc
    zlib
    fuse3
    curl
  ];

  environment.systemPackages = with pkgs; [
    gnumake
    sops
    ssh-to-age
    vscode
    linuxPackages_latest.virtualboxGuestAdditions
    alsa-utils
    arandr
    autofs5
    bat
    bind
    btrfs-progs
    cairo.dev
    curl
    dconf
    desktop-file-utils
    dust
    dracula-theme
    dracula-icon-theme
    engrampa
    exfat
    exfatprogs
    eza
    feh
    filezilla
    firefox
    fish
    fzf

    git
    dconf-editor
    gsettings-desktop-schemas
    gvfs
    inetutils
    jq
    keepassxc
    killall
    kitty
    kdePackages.okular
    lsof
    mako
    ncurses
    neovim
    netcat
    nettools
    networkmanagerapplet
    nextcloud-client
    nfs-utils
    ntfs3g
    onlyoffice-desktopeditors
    openssl.dev # dev needed for openssl headers
    pciutils
    pkg-config
    pwvucontrol
    ripgrep
    signal-desktop
    tcpdump
    udevil
    udiskie
    usbutils
    usermount
    unzip
    wget
    wmctrl
    rofi
    wrapGAppsHook3
    xcape
    xdg-desktop-portal-gtk
    xdg-desktop-portal
    libX11
    xinit
    xclip
    yazi
    zip
  ];

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "24.11"; # Did you read the comment?
}
