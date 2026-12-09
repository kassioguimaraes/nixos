{ config, lib, pkgs, ... }:

{
  imports = [
    {
      # Overwrite conflicts for every managed file, including XDG config files.
      options.home.file = lib.mkOption {
        type = lib.types.attrsOf (lib.types.submodule {
          force = lib.mkForce true;
        });
      };
    }
    ./dev.nix
    ./looks.nix
    ./fish.nix
    ./music.nix
  ];
  # User packages
  home.packages = with pkgs; [
    bitwarden-desktop
    zathura
    kew
    yt-dlp
    bisq2
    gitMinimal
    shotwell
    sxiv
    gimp3-with-plugins
    vim
    curl
    wget
    yazi
    fzf
    unrar-free
    fastfetch
    sxiv
    eza
    nextcloud-client
    obsidian
    obsidian-export
    kdePackages.gwenview
    kdePackages.kate
    vesktop
    umu-launcher
    frame-media-converter
    ffmpeg
    qbittorrent
  ];

  services.easyeffects.enable = true;
  programs.btop = { enable = true; };
  programs.kitty = {
    enable = true;
    settings = {
      window_padding_width = "3 6";
      hide_window_decorations = "yes";
      term = "xterm-256color";
      confirm_os_window_close = "0";
      enable_audio_bell = "no";
    };
  };
  programs.rofi.enable = true;
  programs.bash = {
    enable = true;
    initExtra = ''
      if [[ $(${pkgs.procps}/bin/ps --no-header --pid=$PPID --format=comm) != "fish" && -z ''${BASH_EXECUTION_STRING} ]]
      then
        shopt -q login_shell && LOGIN_OPTION='--login' || LOGIN_OPTION=""
        exec ${pkgs.fish}/bin/fish $LOGIN_OPTION
      fi
    '';
  };
  programs.discord = {
    enable = true;
    # Discord's keybind recorder and push-to-talk only see keys through X11,
    # so keep it on XWayland instead of Electron's native Wayland backend
    package = pkgs.discord.override { commandLineArgs = "--ozone-platform=x11"; };
  };
  stylix.targets.lazygit.colors.enable = false;

  services = { };

  programs.home-manager.enable = true;

}
