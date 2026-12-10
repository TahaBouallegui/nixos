{
  flake.nixosModules.powersave = {...}: {
    # powerprofilesctl profiles for the laptop. Deliberately no thermald:
    # the nixos-hardware t480 module enables `throttled`, the T480 EC
    # throttle-bug fix, which manages the same RAPL power-limit MSRs that
    # thermald writes to — running both fights over them.
    services.power-profiles-daemon.enable = true;
  };
}
