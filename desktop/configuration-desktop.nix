{ config, pkgs, lib, ... }:
{
  imports = [
    ./hardware-configuration-desktop.nix
    ../common/gaming.nix
    ./performance.nix
  ];

  boot.kernelPackages = pkgs.linuxPackages_latest;
  boot.kernelModules = [ "ntsync" ];
  # Short menu window; still enough to pick the scx-lavd specialisation.
  boot.loader.timeout = 1;
  # Only critical kernel messages on the console (hides e.g. the harmless
  # "virt/tdx: TDX not supported" error). Everything still goes to the journal.
  boot.consoleLogLevel = 3;

  # Socket-activated: dockerd (and containers with restart policies) only come
  # up on the first `docker` command, not at boot. Keeps gaming sessions clean.
  virtualisation.docker.enableOnBoot = false;

  boot.initrd.luks.devices."luks-b2a5dc40-ccd0-420f-b2a6-fac62e8186fe".device =
    "/dev/disk/by-uuid/b2a5dc40-ccd0-420f-b2a6-fac62e8186fe";

  # Unlock swap after root so a retried root passphrase reaches it through the
  # keyring. In parallel, a wrong passphrase makes each volume prompt on its own.
  boot.initrd.systemd.services."systemd-cryptsetup@luks\\x2db2a5dc40\\x2dccd0\\x2d420f\\x2db2a6\\x2dfac62e8186fe" = {
    overrideStrategy = "asDropin";
    after = [ "systemd-cryptsetup@luks\\x2d858832cb\\x2db17a\\x2d46c6\\x2daefd\\x2d5aa0783ae4b8.service" ];
  };

  boot.initrd.supportedFilesystems = [ "vfat" ];
  # The CachyOS kernel defaults to ASCII for FAT filenames. Include its charset
  # module so the USB key filesystem can be mounted before root is unlocked.
  boot.initrd.kernelModules = [ "nls_ascii" ];

  boot.initrd.luks.devices."luks-858832cb-b17a-46c6-aefd-5aa0783ae4b8".keyFile =
    "/desktop.key:UUID=9AEF-3B28";
  boot.initrd.luks.devices."luks-858832cb-b17a-46c6-aefd-5aa0783ae4b8".keyFileTimeout = 6;

  boot.initrd.luks.devices."luks-b2a5dc40-ccd0-420f-b2a6-fac62e8186fe".keyFile =
    "/desktop.key:UUID=9AEF-3B28";
  boot.initrd.luks.devices."luks-b2a5dc40-ccd0-420f-b2a6-fac62e8186fe".keyFileTimeout = 6;

  environment.etc."crypttab".text = ''
    steam-games /dev/disk/by-partlabel/steam /root/.secrets/steam.key luks,noauto
  '';

  fileSystems."/home/kassio/games" = {
    device = "/dev/mapper/steam-games";
    fsType = "ext4";
    options = [
      "nofail"
      "x-systemd.device-timeout=10s"
      # Unlock + mount on first access instead of blocking boot on it.
      "noauto"
      "x-systemd.automount"
    ];
  };

  services.displayManager = {
    sddm.enable = true;
    # One of: "plasma", "hyprland", "none+dwm". Also what autologin starts.
    defaultSession = "hyprland";
    autoLogin = {
      enable = true;
      user = "kassio";
    };
  };
  services.displayManager.sddm.wayland.enable = true;
  services.desktopManager.plasma6.enable = true;
  programs.hyprland.enable = true;
  services.xserver.windowManager.dwm.enable = true;

  # Keep the DualShock 4 touchpad from controlling the cursor while
  # preserving the controller itself for games.
  services.udev.extraRules = ''
    SUBSYSTEM=="input", KERNEL=="event*", \
      ATTRS{name}=="Sony Interactive Entertainment Wireless Controller Touchpad", \
      ENV{LIBINPUT_IGNORE_DEVICE}="1"
  '';

  services.xserver.xkb = {
    layout = "br";
    variant = "";
    options = "caps:escape";
  };

  users.users.kassio = {
    isNormalUser = true;
    description = "Kassio Guimaraes";
    extraGroups = [
      "networkmanager"
      "wheel"
      "video"
      "docker"
    ];
    packages = with pkgs; [ ];
  };

  #theming
  stylix = {
    image = pkgs.runCommand "dimmed-wallpaper.png" { } ''
      ${lib.getExe' pkgs.imagemagick "magick"} "${../home/assets/wallpapers/gr.jpg}" -brightness-contrast 0,0 "$out"
    '';
    polarity = "dark";
    fonts.sizes.terminal = 14;
    icons = {
      enable = true;
      package = pkgs.tela-icon-theme;
      light = "Tela-grey";
      dark = "Tela-grey-dark";
    };
  };

  # video card stuff
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.nvidia = {
    powerManagement.enable = true;
    modesetting.enable = true;
    open = true;
  };

  hardware.graphics.extraPackages = with pkgs; [
    nvidia-vaapi-driver
    libvdpau-va-gl
    libva-vdpau-driver
    # Vulkan layer that lets games inside gamescope present straight to it
    # over Wayland (ENABLE_GAMESCOPE_WSI=1, which Steam sets under -e).
    # Without it they fall back to gamescope's Xwayland + copy path.
    gamescope-wsi
  ];
  hardware.graphics.extraPackages32 = [ pkgs.pkgsi686Linux.gamescope-wsi ];

  programs.anime-game-launcher.enable = true;

}
