{ self, inputs, ... }: {
  flake.nixosModules.gaming =
    { pkgs, ... }:
    {
      programs.steam.enable = true;
      programs.steam.extraCompatPackages = with pkgs; [
        proton-ge-bin
      ];

      programs.gamescope = {
        enable = true;
        capSysNice = true; # Recommended for real-time priority
      };
      programs.gamemode.enable = true;

    };
}
