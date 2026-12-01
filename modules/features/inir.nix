{inputs, ...}: {
  flake.nixosModules.inir = {pkgs, ...}: {
    imports = [inputs.inir.nixosModules.inir];

    programs.inir = {
      enable = true;
      users = ["atb"];

      # niri, sddm, pipewire, NetworkManager and Bluetooth already come from
      # features/desktop.nix + the host config; iNiR's desktop bundle would only
      # duplicate them (and swap in its own ii-pixel sddm theme).
      desktop.enable = false;

      # niri's config is declarative, compiled into the wrapped package by
      # features/niri.nix — there is no ~/.config/niri to seed, and seeding one
      # would silently shadow the wrapped config's keybinds.
      niriConfig.seed = false;

      # wl-paste clipboard watchers for iNiR's Mod+V history run as
      # niri spawn-at-startup (see features/niri.nix), outside the inir
      # wrapper's own PATH. secret-tool (libsecret) is what iNiR's
      # KeyringStorage shells out to for API keys / web "Safe Storage".
      extraPackages = [pkgs.wl-clipboard pkgs.libsecret];
    };

    # The shell itself is a systemd *user* service the module wires to
    # niri.service (nixpkgs' niri module's session-handler unit); no
    # spawn-at-startup entry for it belongs in the niri config.
  };
}
