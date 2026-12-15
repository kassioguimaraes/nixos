{ config, pkgs, ... }:

{

  # Bootloader.
  boot.loader.limine.enable = true;
  boot.loader.limine.secureBoot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.plymouth.enable = true;
  boot.kernelParams = [ "quiet" "splash" ];

  #security
  security.polkit.enable = true;
  # services.gnome.gnome-keyring.enable = true;
  # services.displayManager.gdm.enable = true;
  # services.displayManager.sessionPackages = [ pkgs.niri-unstable ];

  #environment.sessionVariables.NIXOS_OZONE_WL = "1";
  # programs.hyprland.enable = true;
  # programs.niri.enable = true;
  # programs.niri.package = pkgs.niri-unstable;
  #environment.pathsToLink = [ "/share/applications" "/share/xdg-desktop-portal"];

  #appimage
  programs.appimage = {
    enable = true;
    binfmt = true;
  };
  #ld
  programs.nix-ld.enable = true;
  #power
  services.power-profiles-daemon.enable = true;
  services.upower.enable = true;

  #graphics
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  # Docker
  virtualisation.docker.enable = true;

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Nix settings
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  nix.settings.substituters = [
    "https://ezkea.cachix.org"
    "https://nix-community.cachix.org"
  ];
  nix.settings.trusted-public-keys = [
    "ezkea.cachix.org-1:ioBmUbJTZIKsHmWWXPe1FSFbeVe+afhfgqgTSNd34eI="
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
  ];
  nix.settings.auto-optimise-store = true;
  # Enable networking
  networking.networkmanager = {
    enable = true;
    plugins = with pkgs; [ networkmanager-openvpn ];
  };
  networking.enableIPv6 = false;
  hardware.bluetooth.enable = true;

  # Set your time zone.
  time.timeZone = "America/Belem";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "pt_BR.UTF-8";
    LC_IDENTIFICATION = "pt_BR.UTF-8";
    LC_MEASUREMENT = "pt_BR.UTF-8";
    LC_MONETARY = "pt_BR.UTF-8";
    LC_NAME = "pt_BR.UTF-8";
    LC_NUMERIC = "pt_BR.UTF-8";
    LC_PAPER = "pt_BR.UTF-8";
    LC_TELEPHONE = "pt_BR.UTF-8";
    LC_TIME = "pt_BR.UTF-8";
  };

  # Enable the X11 windowing system.
  services.xserver.enable = true;

  # Configure console keymap
  console.keyMap = "br-abnt2";

  # Enable CUPS to print documents.
  services.printing.enable = true;

  # Enable sound with pipewire.
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    wireplumber.enable = true;
    extraConfig.pipewire."92-quantum" = {
      "context.properties" = {
        "default.clock.rate" = 48000;
        "default.clock.quantum" = 1024;
        "default.clock.min-quantum" = 1024;
        "default.clock.max-quantum" = 8192;
      };
    };
  };

  # Enable touchpad support (enabled default in most desktopManager).
  # services.xserver.libinput.enable = true;

  # Install firefox.
  programs.firefox.enable = true;

  # Make Neovim available system-wide and use it wherever an editor is needed.
  programs.neovim = {
    enable = true;
    defaultEditor = true;
  };

  programs.thunar = {
    enable = true;
    plugins = with pkgs; [
      thunar-archive-plugin
      thunar-volman
      thunar-media-tags-plugin
    ];
  };

  services.gvfs.enable = true;
  # Home Manager activates at boot, before the user session exists. Its dconf
  # step would otherwise spawn gvfsd without XDG_RUNTIME_DIR, which mounts
  # gvfsd-fuse at ~/.gvfs and leaves a dead mount when the temporary D-Bus
  # session exits (Thunar then fails with "Connection refused" on ~).
  systemd.services.home-manager-kassio.environment.GIO_USE_VFS = "local";
  services.tumbler.enable = true;
  # Allow unfree packages and selected insecure packages needed by desktop apps.
  nixpkgs.config = {
    allowUnfree = true;
    permittedInsecurePackages = [
      "electron-39.8.10"
    ];
  };

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    #  vim # Do not forget to add an editor to edit configuration.nix! The Nano editor is also installed by default.
    #  wget
    # networkmanagerapplet
    p7zip
    unrar
    zip
    unzip
    # file-roller
    libreoffice-qt
    hunspell
    hunspellDicts.pt_BR
    # nautilus
    # nautilus-open-any-terminal
    # evince
    proton-vpn
    chromium
    sbctl
    mpv
    gparted-full
    # polkit_gnome
  ];
  fonts.packages = with pkgs; [
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-cjk-serif
    nerd-fonts.fantasque-sans-mono
  ];

  stylix = {
    enable = true;
    opacity = {
      terminal = 0.97;
      popups = 0.85;
      desktop = 0.85;
    };
    # xcursor version of the rose-pine-hyprcursor theme Hyprland uses
    cursor = {
      package = pkgs.rose-pine-cursor;
      name = "BreezeX-RosePine-Linux";
      size = 24;
    };
    fonts = {
      serif = {
        package = pkgs.noto-fonts;
        name = "Noto Serif";
      };
      sansSerif = {
        package = pkgs.noto-fonts;
        name = "Noto Sans";
      };
      monospace = {
        package = pkgs.nerd-fonts.fantasque-sans-mono;
        # Nerd Fonts v3 family name (the old "FantasqueSansMono" no longer matches)
        name = "FantasqueSansM Nerd Font";
      };
      emoji = {
        package = pkgs.noto-fonts-color-emoji;
        name = "Noto Color Emoji";
      };
    };
  };

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # List services that you want to enable:

  # Enable the OpenSSH daemon.
  # services.openssh.enable = true;

  # Open ports in the firewall.
  # networking.firewall.allowedTCPPorts = [ ... ];
  # networking.firewall.allowedUDPPorts = [ ... ];
  # Or disable the firewall altogether.
  # networking.firewall.enable = false;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "25.11"; # Did you read the comment?

}
