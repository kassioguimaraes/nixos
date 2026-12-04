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

  # A user service instead of an XDG autostart entry: Hyprland doesn't run
  # XDG autostart, but both Hyprland and Plasma bring up graphical-session.target.
  systemd.user.services.antimicrox = {
    Unit = {
      Description = "AntiMicroX gamepad-to-keyboard mapper";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" "tray.target" ];
    };
    Service = {
      ExecStart = "${pkgs.antimicrox}/bin/antimicrox --tray --profile ${config.home.homeDirectory}/antimicro.amgp";
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # The "Steam (Gamescope)" desktop entry lives in ./display-mode.nix, next
  # to the steam-gamescope launcher it shares with TV mode.
}
