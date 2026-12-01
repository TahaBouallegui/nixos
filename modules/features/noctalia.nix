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
  flake.noctaliaSettings = {
    backdrop.enabled = true; # niri's place-within-backdrop layer rule depends on this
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
