{ lib, pkgs, ... }:

let
  displayMode = pkgs.writeShellApplication {
    name = "display-mode";
    runtimeInputs = with pkgs; [
      coreutils
      gnugrep
      gnused
      jq
      kdePackages.libkscreen
      systemd
      wireplumber
    ];
    text = ''
      set -euo pipefail

      # These may be overridden without rebuilding, for example:
      # TV_OUTPUT=HDMI-A-1 TV_AUDIO_MATCH='LG TV' display-mode tv
      tv_output="''${TV_OUTPUT:-}"
      desktop_outputs="''${DESKTOP_OUTPUTS:-}"
      main_output="''${MAIN_OUTPUT:-DP-1}"
      tv_audio_match="''${TV_AUDIO_MATCH:-HDMI}"
      desktop_audio_match="''${DESKTOP_AUDIO_MATCH:-KT USB Audio}"
      tv_mode_match="''${TV_MODE_MATCH:-2560x1440}"
      game_unit="tv-gamepad-ui.service"

      die() {
        echo "display-mode: $*" >&2
        exit 1
      }

      # Hyprland is driven through hyprctl; everything else (Plasma) through
      # kscreen-doctor. hyprctl comes from the system PATH so it always
      # matches the running compositor. The signature check alone is not
      # enough: it can linger in the systemd user environment after logout.
      is_hyprland() {
        [[ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] &&
          hyprctl -j monitors >/dev/null 2>&1
      }

      hypr_monitors() {
        hyprctl -j monitors all
      }

      hypr_eval() {
        local out
        out="$(hyprctl eval "$1")"
        [[ "$out" == ok ]] || die "hyprctl eval failed: $out"
      }

      output_report() {
        # kscreen-doctor emits colors even when stdout is not a terminal.
        # Strip those sequences before parsing its report.
        kscreen-doctor -o | sed $'s/\033\[[0-9;]*m//g'
      }

      output_names() {
        if is_hyprland; then
          hypr_monitors | jq -r '.[].name'
        else
          output_report | sed -nE 's/^Output: [0-9]+ ([^ ]+).*/\1/p'
        fi
      }

      detect_tv() {
        if [[ -n "$tv_output" ]]; then
          printf '%s\n' "$tv_output"
          return
        fi

        local matches
        matches="$(output_names | grep -Ei '^HDMI' || true)"
        [[ "$(printf '%s\n' "$matches" | sed '/^$/d' | wc -l)" -eq 1 ]] ||
          die "could not uniquely detect the TV. Set TV_OUTPUT (connected outputs: $(output_names | tr '\n' ' '))"
        printf '%s\n' "$matches"
      }

      detect_desktops() {
        local tv="$1"
        if [[ -n "$desktop_outputs" ]]; then
          # DESKTOP_OUTPUTS is a whitespace-separated connector list.
          read -r -a configured_outputs <<< "$desktop_outputs"
          printf '%s\n' "''${configured_outputs[@]}"
        else
          output_names | grep -Fxv "$tv"
        fi
      }

      output_enabled() {
        local wanted="$1"
        if is_hyprland; then
          hypr_monitors | jq -r --arg n "$wanted" '.[] | select(.name == $n) | (.disabled | not)'
          return
        fi
        output_report | awk -v wanted="$wanted" '
          /^Output:/ { active = ($3 == wanted); next }
          active && /^[[:space:]]*enabled[[:space:]]*$/ { print "true"; exit }
          active && /^[[:space:]]*disabled[[:space:]]*$/ { print "false"; exit }
        '
      }

      mode_id() {
        local wanted_output="$1" wanted_mode="$2"
        output_report | awk -v output="$wanted_output" -v mode="$wanted_mode" '
          /^Output:/ { active = ($3 == output); next }
          active && /Modes:/ {
            for (i = 1; i <= NF; i++)
              if ($i ~ (":" mode "@")) {
                split($i, fields, ":")
                print fields[1]
              }
            exit
          }
        ' | tail -n1
      }

      set_audio() {
        local pattern="$1" dump sink_id
        # Use human-readable descriptions here: USB device names contain
        # spaces, while PipeWire's internal node names replace them.
        dump="$(wpctl status)" || die "PipeWire is unavailable"
        sink_id="$(
          printf '%s\n' "$dump" |
            sed -nE '/Sinks:/,/Sources:/{s/^[^0-9]*([0-9]+)\. (.*)$/\1\t\2/p;}' |
            grep -iF -- "$pattern" |
            head -n1 |
            cut -f1
        )"
        if [[ -z "$sink_id" ]]; then
          echo "display-mode: no audio sink matched '$pattern'. Available sinks:" >&2
          printf '%s\n' "$dump" | sed -n '/Sinks:/,/Sources:/p' >&2
          exit 1
        fi
        wpctl set-default "$sink_id"
        echo "Audio output: $pattern (node $sink_id)"
      }

      hypr_tv_mode() {
        local tv="$1" desktops="$2" mode output
        # availableModes entries look like "2560x1440@120.00Hz"; take the
        # highest refresh rate at the wanted resolution.
        mode="$(
          hypr_monitors | jq -r --arg n "$tv" --arg m "$tv_mode_match@" '
            .[] | select(.name == $n) | .availableModes[]
            | select(startswith($m)) | rtrimstr("Hz")' |
            sort -t@ -k2 -n | tail -n1
        )"
        [[ -n "$mode" ]] || die "mode $tv_mode_match is unavailable on $tv"

        # Enable the destination first so there is never zero active screens.
        hypr_eval "hl.monitor({ output = \"$tv\", mode = \"$mode\", position = \"auto\", scale = 1, disabled = false })"
        while IFS= read -r output; do
          [[ -n "$output" ]] && hypr_eval "hl.monitor({ output = \"$output\", disabled = true })"
        done <<< "$desktops"
      }

      hypr_desktop_mode() {
        local tv="$1" desktops="$2" output
        # The config describes the desktop layout (TV disabled), so a reload
        # restores it. Skip it when already there to avoid a modeset flicker
        # at login.
        if [[ "$(output_enabled "$tv")" != "true" ]]; then
          while IFS= read -r output; do
            [[ -z "$output" ]] && continue
            [[ "$(output_enabled "$output")" == "true" ]] || { hyprctl reload >/dev/null; return; }
          done <<< "$desktops"
          return
        fi
        hyprctl reload >/dev/null
      }

      # Noctalia Do Not Disturb follows TV mode. A marker file records that TV
      # mode turned it on, so desktop mode (also run at every login) never
      # clears a DND the user enabled by hand. Skipped where noctalia is not
      # running (e.g. Plasma).
      dnd_marker="''${XDG_RUNTIME_DIR:-/tmp}/display-mode-dnd"

      dnd_tv_on() {
        command -v noctalia >/dev/null || return 0
        [[ "$(noctalia msg notification-dnd-status 2>/dev/null)" == off ]] || return 0
        noctalia msg notification-dnd-set on >/dev/null 2>&1 && touch "$dnd_marker" || true
      }

      dnd_tv_off() {
        [[ -e "$dnd_marker" ]] || return 0
        rm -f "$dnd_marker"
        command -v noctalia >/dev/null || return 0
        noctalia msg notification-dnd-set off >/dev/null 2>&1 || true
      }

      tv_mode() {
        local tv desktops output tv_mode_id
        tv="$(detect_tv)"
        desktops="$(detect_desktops "$tv")"

        if is_hyprland; then
          hypr_tv_mode "$tv" "$desktops"
        else
          tv_mode_id="$(mode_id "$tv" "$tv_mode_match")"
          [[ -n "$tv_mode_id" ]] || die "mode $tv_mode_match is unavailable on $tv"

          # Enable the destination first so Plasma never has zero active screens.
          kscreen-doctor "output.$tv.enable" "output.$tv.mode.$tv_mode_id" "output.$tv.primary"
          while IFS= read -r output; do
            [[ -n "$output" ]] && kscreen-doctor "output.$output.disable"
          done <<< "$desktops"
        fi
        set_audio "$tv_audio_match"
        dnd_tv_on

        if [[ "''${1:-}" != "--no-steam" ]]; then
          systemctl --user start "$game_unit"
        fi
        echo "TV mode enabled on $tv"
      }

      desktop_mode() {
        local tv desktops output
        tv="$(detect_tv)"
        desktops="$(detect_desktops "$tv")"
        [[ -n "$desktops" ]] || die "no desktop displays were detected"
        printf '%s\n' "$desktops" | grep -Fxq "$main_output" ||
          die "main output $main_output is not one of the desktop displays"

        if is_hyprland; then
          hypr_desktop_mode "$tv" "$desktops"
        else
          while IFS= read -r output; do
            [[ -z "$output" ]] && continue
            kscreen-doctor "output.$output.enable"
          done <<< "$desktops"
          kscreen-doctor "output.$main_output.primary" "output.$tv.disable"
        fi
        set_audio "$desktop_audio_match"
        dnd_tv_off
        echo "Desktop mode enabled on $(printf '%s' "$desktops" | tr '\n' ' ')"
      }

      show_status() {
        local tv
        tv="$(detect_tv)"
        echo "TV output: $tv ($(output_enabled "$tv"))"
        echo "Desktop outputs:"
        detect_desktops "$tv" | while IFS= read -r output; do
          printf '  %s (%s)\n' "$output" "$(output_enabled "$output")"
        done
        echo
        wpctl status | sed -n '/Sinks:/,/Sources:/p'
      }

      case "''${1:-toggle}" in
        tv) shift; tv_mode "''${1:-}" ;;
        desktop) desktop_mode ;;
        toggle)
          tv="$(detect_tv)"
          if [[ "$(output_enabled "$tv")" == "true" ]]; then
            desktop_mode
          else
            tv_mode
          fi
          ;;
        status) show_status ;;
        *) die "usage: display-mode {tv [--no-steam]|desktop|toggle|status}" ;;
      esac
    '';
  };
  # Steam Gamepad UI inside a nested gamescope (Wayland backend, which is the
  # one that behaves on NVIDIA; no HDR). Profiles match the target screen:
  #   tv      → TV at 2560x1440@120 (what `display-mode tv` sets)
  #   desktop → main monitor DP-1 at 1920x1080@144 (VRR comes from Hyprland's
  #             vrr = 1 on DP-1, so gamescope does not need --adaptive-sync)
  steamGamescope = pkgs.writeShellApplication {
    name = "steam-gamescope";
    runtimeInputs = [ pkgs.coreutils pkgs.procps pkgs.gamescope pkgs.systemd ];
    text = ''
      set -euo pipefail

      case "''${1:-desktop}" in
        tv) width=2560 height=1440 refresh=120 ;;
        desktop) width=1920 height=1080 refresh=144 ;;
        *) echo "usage: steam-gamescope {tv|desktop}" >&2; exit 1 ;;
      esac

      # A Steam client already running outside gamescope would just receive
      # the request and the new gamescope would exit empty. Close it first.
      if pgrep -x steam >/dev/null && ! pgrep -f '(^|/)gamescope(-wl)? ' >/dev/null; then
        echo "Closing the running Steam client to restart it under gamescope"
        ${lib.getExe pkgs.steam} -shutdown || true
        for _ in {1..30}; do
          pgrep -x steam >/dev/null || break
          sleep 1
        done
      fi

      # Launchers send stdout/stderr to /dev/null; keep gamescope's (and
      # Steam's) output in the journal: journalctl --user -t steam-gamescope
      exec systemd-cat -t steam-gamescope gamescope \
        --backend wayland \
        -W "$width" -H "$height" \
        -w "$width" -h "$height" \
        -r "$refresh" \
        --hide-cursor-delay 3000 \
        -f -e \
        -- ${lib.getExe pkgs.steam} -gamepadui
    '';
  };
  # TV mode's Steam: gamescope under Hyprland, plain Gamepad UI under Plasma
  # (which handles the TV itself).
  steamTv = pkgs.writeShellApplication {
    name = "steam-tv";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      if [[ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && hyprctl -j monitors >/dev/null 2>&1; then
        exec ${lib.getExe steamGamescope} tv
      fi
      exec ${lib.getExe pkgs.steam} -gamepadui
    '';
  };
  desktopModeOnLogin = pkgs.writeShellApplication {
    name = "desktop-mode-on-login";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      set -u

      # KScreen and PipeWire can take a moment to become available after the
      # graphical session target starts. Keep trying rather than leaving the
      # display layout Plasma restored from the previous session.
      for attempt in {1..30}; do
        if ${lib.getExe displayMode} desktop; then
          exit 0
        fi
        echo "Desktop mode is not ready (attempt $attempt/30); retrying" >&2
        sleep 1
      done

      echo "Could not restore desktop mode after 30 attempts" >&2
      exit 1
    '';
  };
  gamepadTvWatcher = pkgs.writeShellApplication {
    name = "gamepad-tv-watcher";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      set -euo pipefail

      gamepad="''${GAMEPAD_DEVICE:-/dev/input/by-id/usb-8BitDo_8BitDo_Pro_3_Receiver-event-joystick}"
      if [[ -e "$gamepad" ]]; then
        was_connected=true
        echo "Gamepad is already connected; keeping the boot display mode unchanged"
      else
        was_connected=false
      fi

      echo "Watching for gamepad: $gamepad"
      while true; do
        if [[ -e "$gamepad" ]]; then
          if [[ "$was_connected" == false ]]; then
            was_connected=true
            echo "Gamepad connected; enabling TV mode"
            if ! ${lib.getExe displayMode} tv; then
              echo "Could not enable TV mode; will retry on the next connection" >&2
            fi
          fi
        else
          if [[ "$was_connected" == true ]]; then
            echo "Gamepad disconnected; leaving the current display mode unchanged"
          fi
          was_connected=false
        fi
        sleep 1
      done
    '';
  };
in {
  home.packages = [
    displayMode
    desktopModeOnLogin
    gamepadTvWatcher
    steamGamescope
    steamTv
  ];

  # Same shortcut as Plasma's X-KDE-Shortcuts below. dont_inhibit keeps it
  # working while a fullscreen client (gamescope/Steam) has focus.
  wayland.windowManager.hyprland.extraLuaFiles.display-mode = ''
    hl.bind("End", hl.dsp.exec_cmd("${lib.getExe displayMode} desktop"), { dont_inhibit = true, desc = "Desktop mode" })
  '';

  systemd.user.services.desktop-mode-on-login = {
    Unit = {
      Description = "Restore desktop displays at graphical login";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
      Before = [ "gamepad-tv-watcher.service" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = lib.getExe desktopModeOnLogin;
      RemainAfterExit = true;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  systemd.user.services.gamepad-tv-watcher = {
    Unit = {
      Description = "Enable TV gaming mode when the 8BitDo controller connects";
      After = [
        "graphical-session.target"
        "desktop-mode-on-login.service"
      ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = lib.getExe gamepadTvWatcher;
      Restart = "always";
      RestartSec = 2;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # Steam is launched directly in Gamepad UI.  Do not stop this unit when the
  # display or controller changes: the existing Steam client must stay alive.
  systemd.user.services.tv-gamepad-ui = {
    Unit.Description = "Steam Gamepad UI on the TV";
    Service = {
      ExecStart = lib.getExe steamTv;
      Restart = "on-failure";
      RestartSec = 2;
    };
  };

  xdg.desktopEntries = {
    steam-gamescope = {
      name = "Steam (Gamescope)";
      comment = "Steam Gamepad UI in gamescope on the main monitor (1080p 144Hz)";
      icon = "steam";
      exec = "${lib.getExe steamGamescope} desktop";
      terminal = false;
      categories = [ "Game" ];
    };
    tv-mode = {
      name = "TV Mode";
      comment = "Use the TV for Steam Gamepad UI";
      icon = "steam";
      exec = "${lib.getExe displayMode} tv";
      terminal = false;
      categories = [ "Game" ];
    };
    desktop-mode = {
      name = "Desktop Mode";
      comment = "Restore the desktop monitors and USB audio";
      icon = "preferences-desktop-display";
      exec = "${lib.getExe displayMode} desktop";
      # Plasma registers this as a global shortcut, including over Steam.
      # Always restore the desktop rather than toggling back into TV mode.
      settings."X-KDE-Shortcuts" = "End";
      terminal = false;
      categories = [ "Settings" ];
    };
  };
}
