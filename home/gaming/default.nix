{ config, lib, pkgs, ... }:
{
  home.packages = with pkgs; [
    protonplus
    protonup-qt
    antimicrox
    pulseaudio
    thcrap-steam-proton-wrapper
    (obs-studio.override { cudaSupport = true; })
  ];

  home.file."antimicro.amgp".source = ./antimicro.amgp;

  xdg.configFile."autostart/antimicrox.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=AntiMicroX
    Exec=${pkgs.antimicrox}/bin/antimicrox --tray --profile ${config.home.homeDirectory}/antimicro.amgp
    Terminal=false
    X-GNOME-Autostart-enabled=true
  '';

  # The "Steam (Gamescope)" desktop entry lives in ./display-mode.nix, next
  # to the steam-gamescope launcher it shares with TV mode.
}
