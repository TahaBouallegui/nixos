{
  inputs,
  self,
  ...
}:
{
  flake.wrappersModules.niri =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      options.terminal = lib.mkOption {
        type = lib.types.str;
        default = "kitty";
      };

      config = {
        settings = {
            window-rules = [
              {
                geometry-corner-radius = 8;
                clip-to-geometry = true;
              }
            ];
            layer-rules = [
              # iNiR paints its wallpaper on backdrop layer surfaces (one per
              # panel family); niri must render them between the background and
              # the windows.
              {
                matches = [ { namespace = "quickshell:iiBackdrop"; } ];
                place-within-backdrop = true;
              }
              {
                matches = [ { namespace = "quickshell:wBackdrop"; } ];
                place-within-backdrop = true;
              }
            ];

            outputs = {
              "eDP-1" = {
                mode = "1920x1080@60.020";
                scale = 1.25;
                position = _: {
                  props = {
                    x = 0;
                    y = 0;
                  };
                };
              };
              "HDMI-A-2" = {
                mode = "1920x1080@60";
                position = _: {
                  props = {
                    x = 0;
                    y = -1080;
                  };
                };
                scale = 1;
              };
            };

            cursor = {
              # Bibata-Modern-Ice comes from pkgs.bibata-cursors (features/desktop.nix).
              # niri exports XCURSOR_THEME/XCURSOR_SIZE from these, which is what
              # GTK/Qt/XWayland clients read -- no home-manager needed.
              xcursor-theme = "Bibata-Modern-Ice";
              xcursor-size = 24;
              # Auto hide cursor when I don't need it
              hide-after-inactive-ms = 3000;
              hide-when-typing = true;
            };

            prefer-no-csd = _: { };

            # Needed for Noctalia notification actions / window activation (upstream niri docs).
            debug = _: {
              honor-xdg-activation-with-invalid-serial = true;
            };

            input = {
              focus-follows-mouse = _: { };

              keyboard = {
                xkb = {
                  layout = "us,fr";
                  options = "grp:alt_shift_toggle,caps:escape";
                };
                repeat-rate = 40;
                repeat-delay = 250;
              };

              touchpad = {
                natural-scroll = _: { };
                tap = _: { };
              };

              mouse = {
                accel-profile = "flat";
              };
            };

            binds = {
              "Mod+Return".spawn = config.terminal;

              "Mod+Q".close-window = _: { };
              "Mod+D".maximize-column = _: { };
              "Mod+F".fullscreen-window = _: { };
              "Mod+Shift+F".toggle-window-floating = _: { };
              "Mod+C".center-column = _: { };

              "Mod+H".focus-column-left = _: { };
              "Mod+L".focus-column-right = _: { };
              "Mod+K".focus-workspace-up = _: { };
              "Mod+J".focus-workspace-down = _: { };

              "Mod+Left".focus-column-left = _: { };
              "Mod+Right".focus-column-right = _: { };
              "Mod+Up".focus-workspace-up = _: { };
              "Mod+Down".focus-workspace-down = _: { };

              "Mod+Shift+H".move-column-left = _: { };
              "Mod+Shift+L".move-column-right = _: { };
              "Mod+Shift+K".move-window-up = _: { };
              "Mod+Shift+J".move-window-down = _: { };

              "Mod+1".focus-workspace = "w0";
              "Mod+2".focus-workspace = "w1";
              "Mod+3".focus-workspace = "w2";
              "Mod+4".focus-workspace = "w3";
              "Mod+5".focus-workspace = "w4";
              "Mod+6".focus-workspace = "w5";
              "Mod+7".focus-workspace = "w6";
              "Mod+8".focus-workspace = "w7";
              "Mod+9".focus-workspace = "w8";
              "Mod+0".focus-workspace = "w9";

              "Mod+Shift+1".move-column-to-workspace = "w0";
              "Mod+Shift+2".move-column-to-workspace = "w1";
              "Mod+Shift+3".move-column-to-workspace = "w2";
              "Mod+Shift+4".move-column-to-workspace = "w3";
              "Mod+Shift+5".move-column-to-workspace = "w4";
              "Mod+Shift+6".move-column-to-workspace = "w5";
              "Mod+Shift+7".move-column-to-workspace = "w6";
              "Mod+Shift+8".move-column-to-workspace = "w7";
              "Mod+Shift+9".move-column-to-workspace = "w8";
              "Mod+Shift+0".move-column-to-workspace = "w9";

              # iNiR overlays; `inir` is on PATH via the module's systemPackages.
              "Mod+S".spawn-sh = "inir overview toggle";
              "Ctrl+Alt+Delete".spawn-sh = "inir session toggle";

              # Audio/brightness routed through iNiR so the OSD follows the
              # panel family. (niri's allow-when-locked=true is a kdl *property*;
              # the wrapper-modules settings encoder emits attrset entries as kdl
              # *nodes*, so niri reads it as a second action and refuses the
              # config — these keys are therefore inert while the screen is
              # locked. Upstream iNiR ships these binds seeded in its own
              # config.d if that ever needs restoring.)
              "XF86AudioMicMute".spawn-sh = "inir audio micMute";
              "XF86AudioMute".spawn-sh = "inir audio mute";
              "XF86AudioRaiseVolume".spawn-sh = "inir audio volumeUp";
              "XF86AudioLowerVolume".spawn-sh = "inir audio volumeDown";
              "XF86MonBrightnessDown".spawn-sh = "inir brightness decrement";
              "XF86MonBrightnessUp".spawn-sh = "inir brightness increment";

              "Mod+Ctrl+H".set-column-width = "-5%";
              "Mod+Ctrl+L".set-column-width = "+5%";
              "Mod+Ctrl+J".set-window-height = "-5%";
              "Mod+Ctrl+K".set-window-height = "+5%";

              "Mod+WheelScrollDown".focus-column-left = _: { };
              "Mod+WheelScrollUp".focus-column-right = _: { };
              "Mod+Ctrl+WheelScrollDown".focus-workspace-down = _: { };
              "Mod+Ctrl+WheelScrollUp".focus-workspace-up = _: { };

              "Mod+Ctrl+S".spawn-sh =
                "${lib.getExe config.pkgs.grim} -l 0 - | ${config.pkgs.wl-clipboard}/bin/wl-copy";

              "Mod+Shift+E".spawn-sh =
                "${config.pkgs.wl-clipboard}/bin/wl-paste | ${lib.getExe config.pkgs.swappy} -f -";

              "Mod+Shift+S".spawn-sh = lib.getExe (
                config.pkgs.writeShellApplication {
                  name = "screenshot";
                  text = ''
                    ${lib.getExe config.pkgs.grim} -g "$(${lib.getExe config.pkgs.slurp} -w 0)" - \
                    | ${config.pkgs.wl-clipboard}/bin/wl-copy
                  '';
                }
              );

              "Mod+Ctrl+Slash".show-hotkey-overlay = _: { };

              "Mod+G".spawn-sh = self.mkWhichKeyExe config.pkgs [
                {
                  key = "b";
                  desc = "Bluetooth radio toggle";
                  cmd = lib.getExe (
                    config.pkgs.writeShellApplication {
                      name = "bt-power-toggle";
                      text = ''
                        if bluetoothctl show | grep -q "Powered: yes"; then
                          bluetoothctl power off
                        else
                          bluetoothctl power on
                        fi
                      '';
                    }
                  );
                }
                {
                  key = "w";
                  desc = "Control center (network tab)";
                  cmd = "inir controlPanel open";
                }
                {
                  key = "l";
                  desc = "Librewolf";
                  cmd = "librewolf";
                }
                {
                  key = "d";
                  desc = "Discord";
                  cmd = "vesktop";
                }
                {
                  key = "s";
                  desc = "Pavucontrol";
                  cmd = "${lib.getExe pkgs.pavucontrol}";
                }
              ];
            };

            layout = {
              gaps = 8;

              shadow = {
                on = _: { };
                softness = 30;
                spread = 5;
              };

              focus-ring = {
                width = 0;
                active-color = "#${self.themeNoHash.base09}";
              };
            };

            workspaces =
              let
                settings = {
                  layout.gaps = 5;
                };
              in
              {
                "w0" = settings;
                "w1" = settings;
                "w2" = settings;
                "w3" = settings;
                "w4" = settings;
                "w5" = settings;
                "w6" = settings;
                "w7" = settings;
                "w8" = settings;
                "w9" = settings;
              };

            xwayland-satellite.path = lib.getExe config.pkgs.xwayland-satellite;

            spawn-at-startup = [
              # Clipboard history behind iNiR's Mod+V: wl-paste feeds the
              # shell's accel store. The watcher scripts live in the user's
              # synced shell copy (~/.config/quickshell/inir), created by
              # inir.service (starts with niri.service) — the first login
              # after a package switch may race it; later sessions are fine.
              [
                "bash"
                "-c"
                "wl-paste --no-newline --type text --watch ~/.config/quickshell/inir/scripts/lib/accel-run clipboard-store &"
              ]
              [
                "bash"
                "-c"
                "wl-paste --type image --watch ~/.config/quickshell/inir/scripts/clipboard-image-store.sh &"
              ]
            ];
          };
      };
    };

  perSystem = { pkgs, ... }: {
    packages.niri = inputs.wrapper-modules.wrappers.niri.wrap {
      inherit pkgs;
      imports = [ self.wrappersModules.niri ];
    };
  };
}
