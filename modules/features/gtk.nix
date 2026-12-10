{
  flake.nixosModules.gtk = {lib, ...}: let
    # Theme packages (adw-gtk3, whitesur-icon-theme, bibata-cursors) are
    # installed by desktop.nix, which imports this module.
    gtkTheme = "adw-gtk3-dark";
    iconTheme = "WhiteSur-dark";
    cursorTheme = "Bibata-Modern-Ice";

    # System-wide fallback: GTK reads ~/.config/gtk-{3,4}/settings.ini first
    # and only falls back to /etc/xdg/..., so this pins themes for fresh
    # accounts/hosts while user settings still win. The dconf profile below
    # does the same for the org.gnome/desktop/interface keys, which GTK and
    # libadwaita read directly (no settings daemon needed under niri). No
    # GTK_THEME env var: it's discouraged with adw-gtk3.
    settings = ''
      [Settings]
      gtk-theme-name = ${gtkTheme}
      gtk-icon-theme-name = ${iconTheme}
      gtk-cursor-theme-name = ${cursorTheme}
      gtk-cursor-theme-size = 24
      gtk-application-prefer-dark-theme = 1
    '';
  in {
    environment.etc = {
      "xdg/gtk-3.0/settings.ini".text = settings;
      "xdg/gtk-4.0/settings.ini".text = settings;
    };

    programs.dconf = {
      enable = lib.mkDefault true;
      profiles.user.databases = [
        {
          settings = {
            "org/gnome/desktop/interface" = {
              gtk-theme = gtkTheme;
              icon-theme = iconTheme;
              color-scheme = "prefer-dark";
              cursor-theme = cursorTheme;
            };
          };
        }
      ];
    };
  };
}
