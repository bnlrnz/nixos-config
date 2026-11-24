{ config, pkgs, lib, ... }:
let
  unstableTarball = fetchTarball
    "https://github.com/NixOS/nixpkgs/archive/nixos-unstable.tar.gz";

  myEditor = "dev.zed.Zed.desktop"; 
  textMimeTypes = [
    "text/plain"
    "text/html"
    "text/css"
    "text/csv"
    "text/markdown"
    "text/x-vcard"
    "text/x-csrc"
    "text/x-chdr"
    "text/x-c++src"
    "text/x-c++hdr"
    "text/x-python"
    "text/x-shellscript"
    "text/x-patch"
    "text/x-diff"
    "application/json"
    "application/xml"
    "application/toml"
    "application/yaml"
    "application/javascript"
    "application/x-desktop"
  ];
in
{
  # default apps / file associations
  xdg.mime.defaultApplications = (lib.genAttrs textMimeTypes (name: myEditor)) // {
    "application/pdf" = "org.kde.okular.desktop";
    "image/png" = "feh.desktop";
    "image/jpeg" = "feh.desktop";
  };

  # add unstable channel
  nixpkgs.config = {
    packageOverrides = pkgs: {
      unstable = import unstableTarball { config = config.nixpkgs.config; };
    };
  };

  # linux kernel package
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # automatic store optimization
  nix.optimise.automatic = true;

  # garbage collection
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  # enable fish
  programs.fish.enable = true;
  # rebuilds can be terribly slow because of fish rebuilding caches
  # documentation.man.generateCaches = false;

  # gnome settings/themes
  programs.dconf.enable = true;
  programs.dconf.profiles.user.databases = [
    {
      settings."org/gnome/desktop/interface" = {
        color-scheme = "prefer-dark";
        cursor-theme= "phinger-cursors-light";
        gtk-theme = "Dracula";
        icon-theme = "Dracula";
        font-name = "Sans 11";
        document-font-name = "Noto Sans Medium 11";
        monospace-font-name = "Noto Sans Mono Medium 11";
      };
    }
  ];

  # setup thunar
  programs.thunar.enable = true;
  programs.xfconf.enable = true;
  programs.thunar.plugins = with pkgs; [
    thunar-archive-plugin
    thunar-volman
  ];

  # for thumbnails
  services.tumbler.enable = true;

  qt.platformTheme = "lxqt";

  xdg.portal = {
    enable = true;
    extraPortals = [
      pkgs.xdg-desktop-portal-gtk 
      #pkgs.xdg-desktop-portal-hyprland # handled by programs.hyprland.enable
      #pkgs.xdg-desktop-portal-wlr
    ];
    config = {
      common = {
        # Use the GTK portal as a fallback for file pickers/Thunar
        default = [ "gtk" ];
      };
      hyprland = {
        default = [ "hyprland" "gtk" ];
      };
    };
  };

  # setup wireshark - setcap and so on
  programs.wireshark.enable = true;

  # this should work, but does not...
  # programs.tcpdump.enable = true;
  # lets do it by hand until fixed:
  security.wrappers.tcpdump = {
    owner = "root";
    group = "pcap";
    capabilities = "cap_net_raw+p";
    permissions = "u+rx,g+x";
    source = lib.getExe pkgs.tcpdump;
  };
  users.groups.pcap = { };

  # add tcpreplay group
  users.groups.tcpreplay = { };

  # enable polkit
  security.polkit.enable = true;

  # idle and lock
  # allow pam access for swaylock
  programs.hyprlock.enable = true;

  # kwallet needed by python keyring
  security.pam.services.kdewallet.enableKwallet = true;

  # Allow unfree packages
  # nixpkgs.config.allowUnfree = true;
  allowUnfreePackages = [
      "lmstudio"
      "webex"
      "mongodb-ce"
      "mongodb-compass"
      "libsciter"
      "google-chrome"
      "vscode"
      "corefonts"
      "vista-fonts"
      "steam"
      "steam-original"
      "steam-run"
      "steam-unwrapped"
    ];

  fonts = {
    packages = with pkgs; [
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-color-emoji
      font-awesome
      nerd-fonts.jetbrains-mono
      source-han-sans
      open-sans
      google-fonts
      corefonts
      vista-fonts
    ];
    fontconfig.defaultFonts = {
      serif = [ "Noto Serif" "Source Han Serif" ];
      sansSerif = [ "Open Sans" "Source Han Sans" ];
      emoji = [ "Noto Color Emoji" ];
    };
    enableDefaultPackages = true;
  };

  # shared libs
  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [
    libcxx
    libxcb
    libxkbcommon
    libpcap
    openssl
    stdenv.cc.cc
    zlib
    fuse3
    curl
    wayland
  ];

  # ausweisapp
  programs.ausweisapp.enable = true;
  programs.ausweisapp.openFirewall = true;

  # for suggestion if package is not installed
  programs.command-not-found.enable = true;

  # firefox
  programs.firefox = {
    enable = true;
    policies = {
      DisableFirefoxStudies = true;
      DisableTelemetry = true;
      DontCheckDefaultBrowser = true;
      FirefoxHome = {
        SponsoredStories = false;
        SponsoredTopSites = false;
        Stories = false;
      };
      GenerativeAI = {
        Enabled = false;
      };
      SearchEngines = {
        Remove = [
          "Perplexity"
        ];
      };
    };
  };



  environment.systemPackages = with pkgs; [
    ### unfree packages
    webex
    #mongodb-ce
    #mongodb-compass
    libsciter
    google-chrome
    vscode
    ###
    #allure # testing report tool, had this for pySCASso
    alsa-utils # audiostuff, alsa-mixer and others
    android-tools
    autofs5
    bat
    bind
    binwalk
    blueman
    bluez
    bluez-tools
    brightnessctl
    btop
    btrfs-progs
    #cairo.dev
    clang
    cliphist
    cmake
    cmakeCurses
    cpuid
    curlFull.dev # only dev has curl-config
    dconf
    desktop-file-utils
    dig
    wstunnel # websocket tunnel; I used it to hide wireguard VPN
    wireguard-tools
    dust
    dracula-theme
    dracula-icon-theme
    engrampa
    exfat
    exfatprogs
    eza
    feh
    filezilla
    fish
    fzf
    font-awesome
    gcc
    gdb
    ghex
    gimp
    gio-sharp
    git
    glib.dev
    glibc
    dconf-editor
    gnumake
    gobject-introspection
    gparted
    grim
    gsettings-desktop-schemas
    gtk2
    gtk3
    gtk4
    guvcview # webcam settings
    gvfs
    inetutils
    jq
    keepassxc
    killall
    kitty
    libcap
    libglibutil
    libreoffice
    hunspell
    hunspellDicts.de-de
    hunspellDicts.en-us
    hyphenDicts.de-de # hyphenation for german
    kdePackages.kwallet
    kdePackages.okular
    libsForQt5.qt5ct
    libsForQt5.qtstyleplugin-kvantum
    lsof
    lxappearance
    lxqt.lxqt-policykit
    meson
    mpv
    ncurses
    freshfetch
    neovim
    netcat
    nettools
    unstable.noctalia
    networkmanagerapplet
    nextcloud-client
    nfs-utils
    nil
    ninja
    nixos-firewall-tool
    nmap
    ntfs3g
    obconf
    okteta
    onlyoffice-desktopeditors
    opencloud-desktop
    unstable.opencode
    openssl.dev # dev needed for openssl headers
    patchelf
    pciutils
    phinger-cursors
    pkg-config
    polkit_gnome
    protontricks
    protonup-ng # update manager for proton
    pwvucontrol
    python314
    qalculate-gtk
    ripgrep
    ripgrep-all
    rustdesk-flutter
    scrcpy # android screensharing via adb
    unstable.signal-desktop
    slurp
    sqlite
    sqlitebrowser
    satty
    ssh-to-age
    sops
    swappy
    tcpdump
    tcpreplay
    telegram-desktop
    themechanger
    thunderbird
    tmux
    udevil
    udiskie
    unstable.hyprmoncfg
    hyprshot
    hyprpolkitagent
    unstable.nwg-look
    unstable.threema-desktop # currently broken 10/07/2024
    # unstable.tshark.dev
    usbutils
    usermount
    usrsctp
    unzip
    vim
    vulkan-tools
    wayland
    wayland-pipewire-idle-inhibit
    wayscriber
    wget
    wireshark
    wl-clipboard
    wlogout
    #unstable.wlr-layout-ui
    wlr-randr
    wrapGAppsHook3
    x2goclient
    xfce4-settings
    libX11
    xinit
    xwayland
    yazi # terminal file browser
    unstable.zed-editor
    zellij
    zip
    zoxide
  ];
}
