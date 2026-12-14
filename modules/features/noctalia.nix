{
  self,
  inputs,
  ...
}: {
  # Declarative Noctalia shell config through inputs.wrappers
  # (Lassulus/wrappers modules/noctalia: settings -> generated config.toml).
  #
  # Workflow: configure in the Noctalia Settings GUI, then run
  # `noctalia config export` and fold the result into `noctaliaSettings`
  # below. The GUI saves to ~/.local/state/noctalia/settings.toml, which
  # always wins over this layer (upstream design), and per-machine state
  # (wallpapers, avatar, lockscreen geometry, location) should stay out of
  # here.
  # Folded from the live GUI state (~/.local/state/noctalia/settings.toml) on
  # 2026-12-14. Per-machine state stays out per the note above: location,
  # lockscreen widget geometry (per-output login boxes), avatar, wallpaper
  # paths -- only the portable wallpaper behavior flags are kept. The f32
  # artifact on bar scale (1.0500000081956387) is normalized to 1.05.
  flake.noctaliaSettings = {
    config_version = 20;

    backdrop.enabled = true; # niri's place-within-backdrop layer rule depends on this

    bar.default = {
      capsule = true;
      center = ["audio_visualizer"];
      end = ["status" "media" "group:g1" "clock" "date"];
      margin_ends = "0%";
      position = "left";
      scale = 1.05;
      start = ["control-center" "workspaces"];
      thickness = 45;
      widget_spacing = 10;
      capsule_group = [
        {
          accordion = false;
          accordion_direction = "end";
          border_width = 1.0;
          enabled = true;
          fill = "surface_container";
          id = "g1";
          members = ["notifications" "network" "bluetooth" "volume" "battery"];
          opacity = 1.0;
          padding = 3.0;
        }
      ];
    };

    brightness.sync_all_monitors = true;

    desktop_widgets = {
      schema_version = 2;
      widget_order = [];
      grid = {
        cell_size = 16;
        major_interval = 4;
        visible = true;
      };
      widget = {};
    };

    dock = {
      concave_edge_corners = false;
      enabled = true;
      launcher_position = "start";
      radius = 25;
      reserve_space = false;
      show_dots = true;
      show_instance_count = false;
      smart_auto_hide = true;
    };

    hot_corners.enabled = true;

    idle = {
      behavior_order = ["lock" "screen-off" "lock-and-suspend"];
      behavior = {
        lock = {
          action = "lock";
          enabled = true;
          timeout = 600.0;
        };
        "lock-and-suspend" = {
          action = "lock_and_suspend";
          enabled = true;
          timeout = 90000.0;
        };
        "screen-off" = {
          action = "screen_off";
          enabled = true;
          timeout = 660.0;
        };
      };
    };

    plugins.enabled = [];

    shell = {
      font_family = "JetBrainsMono NF";
      niri_overview_type_to_launch_enabled = true;
      polkit_agent = true;
      launcher.layout = "simple";
      screen_corners = {
        enabled = true;
        size = 24;
      };
    };

    system.monitor.gpu_poll_seconds = 0;

    theme = {
      builtin = "Catppuccin";
      community_palette = "Oxocarbon";
      mode = "dark";
      shell_mode = "dark";
      source = "wallpaper";
      wallpaper_scheme = "m3-content";
      templates.builtin_ids = ["btop" "cava" "gtk3" "gtk4" "qt"];
    };

    wallpaper = {
      transition_on_startup = true;
      automation.enabled = true;
    };

    widget = {
      "control-center" = {
        capsule = false;
        custom_image = "/home/atb/Pictures/150px-Nix-snowflake-colours.svg.png";
        custom_image_colorize = true;
        glyph = "brand-snowflake";
      };
      date.format = "{:%d %m}";
      network.show_label = false;
      status = {
        hide_when_empty = true;
        type = "aristides/udiskie:status";
      };
      volume.show_label = false;
      workspaces = {
        hide_when_empty = true;
        show_labels = false;
      };
    };
  };

  flake.wrappersModules.noctalia = {config, ...}: {
    config.settings = self.noctaliaSettings;
  };

  perSystem = {pkgs, ...}: {
    packages.noctalia =
      (
        inputs.wrappers.wrapperModules.noctalia.apply
        {
          inherit pkgs;
          imports = [self.wrappersModules.noctalia];
        }
      ).wrapper;
  };

  flake.nixosModules.noctalia = {pkgs, ...}: let
    selfpkgs = self.packages."${pkgs.stdenv.hostPlatform.system}";
    toml = pkgs.formats.toml {};
  in {
    programs.noctalia = {
      enable = true;
      package = selfpkgs.noctalia; # no bare pkgs.noctalia alongside the wrapper
    };

    # The wrapper's config.toml is exposed via NOCTALIA_CONFIG_HOME, but
    # noctalia 5.6.0 ignores that variable when loading config (probed: an
    # export run with NOCTALIA_CONFIG_HOME pointed at a probe dir shows none
    # of its contents, while XDG_CONFIG_HOME does) — upstream docs promise it,
    # upstream loader doesn't honor it yet. Mount the same file at the
    # documented system-defaults location instead ($XDG_CONFIG_DIRS/noctalia,
    # = /etc/xdg/noctalia), which loads below both ~/.config/noctalia and the
    # GUI's state file. Drop this once noctalia honors NOCTALIA_CONFIG_HOME.
    environment.etc."xdg/noctalia/config.toml".source =
      toml.generate "noctalia-config" self.noctaliaSettings;
  };
}
