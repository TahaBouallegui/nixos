{self, ...}: let
  version = "1.0.6";

  mkOpennow = pkgs:
    pkgs.stdenv.mkDerivation (finalAttrs: {
      pname = "opennow";
      inherit version;

      # Qt desktop release (AppImage/deb/flatpak upstream, no distro packaging).
      # The deb embeds a linuxdeploy AppDir at /opt/opennow: Qt 6.8, SDL3, ICU,
      # FFmpeg 7 and the xcb/wayland stacks all bundled with RUNPATH
      # $ORIGIN/../lib; the deb's Depends list exactly what is left to the
      # system. Repackaged NixOS-style: dpkg extract, autoPatchelf (interpreter
      # + RUNPATH for the SONAMEs below), thin wrapper over upstream's AppRun
      # for what linuxdeploy only wires up at runtime (dlopened libssl/vulkan,
      # VAAPI driver search on a /run/opengl-driver system).
      # Update: version + hash from https://github.com/OpenCloudGaming/OpenNOW/releases
      # (OpenNOW-Qt-<ver>-Linux-x64.deb digest, or SHA256SUMS asset).
      src = pkgs.fetchurl {
        url = "https://github.com/OpenCloudGaming/OpenNOW/releases/download/v${version}/OpenNOW-Qt-${version}-Linux-x64.deb";
        hash = "sha256-RDHu1wJUfYtu0myhyDgnGRfMYC2+0pNs8RDD5H7amgs=";
      };

      nativeBuildInputs = with pkgs; [
        dpkg
        autoPatchelfHook
        makeWrapper
      ];

      # SONAMEs the bundle leaves to the system (deb Depends): glvnd dispatch
      # (libGLX/libOpenGL/libEGL), libwayland-client, X11/xcb core, font stack,
      # libudev (dlopened by SDL3), libva (linked by opennow-streamer),
      # krb5+gpg-error (needed by the bundled libQt6Network/libgcrypt),
      # libstdc++.
      buildInputs = with pkgs; [
        libglvnd
        libdrm
        wayland
        libx11
        libxcb
        fontconfig
        freetype
        zlib
        openssl
        alsa-lib
        systemd
        libva
        libkrb5
        libgpg-error
        stdenv.cc.cc
      ];

      # The vendored Ubuntu krb5 stack is linked against libcom_err.so.2,
      # which nixpkgs hasn't shipped for years. Drop it and let libQt6Network
      # (its only consumer) resolve against pkgs.libkrb5 — same SONAMEs
      # (libgssapi_krb5.so.2, libkrb5.so.3, libk5crypto.so.3,
      # libkrb5support.so.0), consistently linked against libcom_err.so.3.
      #
      # Same story for the libva-fallback copies: they're Ubuntu's libva 2.20,
      # which opens VA drivers via vaDriverInit_1_20 — today's intel-media-
      # driver exports only vaDriverInit_1_24, so the VAAPI probe dies with
      # "No hardware video backend is available". Upstream's AppRun hook
      # always picks this fallback on NixOS (its ldconfig -p check finds
      # nothing — NixOS keeps its ld.so.cache outside glibc's store dir),
      # and the deb ships no matching driver anyway (/usr/lib/dri). Symlink
      # the pair to pkgs.libva, the same version the system's VA drivers
      # under /run/opengl-driver were built against.
      postInstall = ''
        rm $out/usr/lib/{libgssapi_krb5,libkrb5,libk5crypto,libkrb5support}.so.*
        rm $out/usr/lib/libva-fallback/{libva,libva-drm}.so.2
        ln -s ${pkgs.libva.out}/lib/libva.so.2 $out/usr/lib/libva-fallback/libva.so.2
        ln -s ${pkgs.libva.out}/lib/libva-drm.so.2 $out/usr/lib/libva-fallback/libva-drm.so.2
      '';

      # Bundled Qt plugins/libs: don't strip, nothing to save at this point.
      dontStrip = true;

      unpackPhase = ''
        runHook preUnpack
        dpkg-deb -x $src unpacked
        cd unpacked
        runHook postUnpack
      '';

      installPhase = ''
        runHook preInstall
        # AppDir root: AppRun, AppRun.wrapped, usr/{bin,lib,plugins,qml,share}
        cp -a opt/opennow $out
        chmod -R u+w $out
        # Menu bits: desktop entry (Exec=opennow-qt, Icon=io.github.opencloudgaming.OpenNOW),
        # hicolor icons, appdata.
        cp -r usr/share $out/share
        runHook postInstall
      '';

      postFixup = ''
        # AppRun sources upstream's Qt-theme + VAAPI libva-fallback hooks, then
        # execs usr/bin/opennow-qt (which launches the opennow-core helper and
        # loads libopennow_streamer_ffi in-process; all found relative to the
        # AppDir). libssl.so.3 is dlopened by the Qt tls plugin and libvulkan by
        # SDL3 — neither is an ELF NEEDED, so autoPatchelf can't wire them.
        # LIBVA_DRIVERS_PATH points libva (store or bundled fallback) at the
        # DRI drivers on /run/opengl-driver, mirroring moonlight-qt's wrapper.
        # XKB_CONFIG_ROOT: the bundle vendors Ubuntu's libxkbcommon, whose
        # baked-in default include path /usr/share/X11/xkb doesn't exist on
        # NixOS (wayland keymap compile fails); xkbcommon honors this env var.
        # /run/opengl-driver/lib on LD_LIBRARY_PATH: the streamer dlopens
        # libcuda.so.1/libnvcuvid.so.1 for the CUDA/NVDEC backend, and NixOS
        # keeps those out of the ld.so.cache (nvidia module only lands them
        # on /run/opengl-driver).
        makeWrapper $out/AppRun $out/bin/opennow-qt \
          --prefix LD_LIBRARY_PATH : "/run/opengl-driver/lib:${pkgs.lib.makeLibraryPath [pkgs.openssl pkgs.vulkan-loader]}" \
          --set LIBVA_DRIVERS_PATH "/run/opengl-driver/lib/dri" \
          --set XKB_CONFIG_ROOT "${pkgs.xkeyboard-config}/share/X11/xkb"
      '';

      meta = with pkgs.lib; {
        description = "Open-source controller-first GeForce NOW client";
        homepage = "https://github.com/OpenCloudGaming/OpenNOW";
        license = licenses.mit;
        platforms = ["x86_64-linux"];
      };
    });
in {
  perSystem = {
    pkgs,
    system,
    ...
  }: {
    packages =
      if system == "x86_64-linux"
      then {
        opennow = mkOpennow pkgs;
      }
      else {};
  };

  flake.nixosModules.opennow = {pkgs, ...}: {
    environment.systemPackages = [
      self.packages."${pkgs.stdenv.hostPlatform.system}".opennow
    ];
  };
}
