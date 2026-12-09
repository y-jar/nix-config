# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: Herdr desktop app + herdr-core, from pinned stable releases.
# -=-=-=-=-=-=-=-=-=-=-=
# The app ships as a prebuilt Linux binary (gpui/wgpu); the core is static.
# The app finds the core via HERDR_CORE_DIRS/PATH.
#
# =-=-=-=-=[UPDATING] =-=-=-=-=
# Versions and hashes live in ../../../stupidSuperUnstable.toml
# ([herdr-desktop]; generated: do not edit by hand). Update them with:
#
#   nix run .#update-herdr-desktop
#   nix run .#update -- --only herdr
#
# The updater (resjar/scripts/update-herdr-desktop.py) reads the stable manifests
#   https://releases.herdr.dev/app/latest.json
#   https://releases.herdr.dev/core/latest.json
# picks the linux-x86_64 entry, checks core >= the app's core_min, rewrites
# the sources file, prints a diff, and runs `nix build .#herdr-desktop`.
# If the build fails it restores the old sources. Flags:
#   --check      exit 1 if an update is available, write nothing
#   --dry-run    print the diff, write nothing, do not build
#   --no-build   write the new sources, skip the verification build
#
# Manual fallback (same fields):
#   curl -fsSL https://releases.herdr.dev/app/latest.json  | jq '{version, core_min, target: .targets["linux-x86_64"]}'
#   curl -fsSL https://releases.herdr.dev/core/latest.json | jq '{version, target: .targets["linux-x86_64"]}'
# Use the HEX sha256 values (do not prefix with `sha256-`; SRI needs base64).
#
# Stable channel only: latest.json, never master/beta.
# aarch64: the manifests have linux-aarch64 entries; add a per-system
# selection and "aarch64-linux" to meta.platforms when needed.
#
# The release app self-updates by downloading beside itself, which cannot
# write into /nix/store. This sources file + `nhs` is the update path.
#
# If the app fails to start with a missing shared library, `nix log` lists the
# NEEDED lib autoPatchelfHook could not satisfy: add it to buildInputs. libs
# the app dlopen()s (EGL/Vulkan/Wayland) belong in postFixup's LD_LIBRARY_PATH.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  makeDesktopItem,
  libxcb,
  libxkbcommon,
  wayland,
  libglvnd,
  vulkan-loader,
}:

let
  pinned = builtins.fromTOML (builtins.readFile ../../../stupidSuperUnstable.toml);
  sources = pinned.herdr-desktop;

  desktopItem = makeDesktopItem {
    name = "herdr-app";
    desktopName = "Herdr";
    comment = "Terminals and coding agents that keep running";
    exec = "herdr-app";
    icon = "herdr-app";
    categories = [ "Development" ];
    terminal = false;
    extraConfig = {
      StartupWMClass = "herdr-app";
    };
  };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "herdr-desktop";

  # App release version. The core is pinned separately in the sources file.
  version = sources.app.version;

  # App tarball: `herdr-app/herdr-app` + `herdr-app.svg` + licenses.
  src = fetchurl {
    url = sources.app.url;
    sha256 = sources.app.sha256;
  };

  # Core tarball: static `herdr-core` binary (we add the `hc` symlink).
  coreSrc = fetchurl {
    url = sources.core.url;
    sha256 = sources.core.sha256;
  };

  nativeBuildInputs = [
    autoPatchelfHook # rewrite the prebuilt binary's interpreter + RUNPATH
    makeWrapper # wrapper for dlopen libs / core discovery
  ];
  # NEEDED (linked) libs and the compiler runtime. autoPatchelfHook fails the
  # build if one of these is missing, naming the exact soname. Add it here.
  buildInputs = [
    libxcb
    libxkbcommon
    stdenv.cc.cc.lib # libgcc_s.so.1
  ];

  unpackPhase = ''
    runHook preUnpack
    mkdir -p app core
    tar -xzf "$src" -C app
    tar -xzf "$coreSrc" -C core
    runHook postUnpack
  '';

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin" "$out/libexec/herdr-desktop" "$out/libexec/herdr-core"

    install -Dm755 core/herdr-core "$out/libexec/herdr-core/herdr-core"
    ln -s ../libexec/herdr-core/herdr-core "$out/bin/herdr-core"
    ln -s herdr-core "$out/bin/hc"

    install -Dm755 app/herdr-app/herdr-app "$out/libexec/herdr-desktop/herdr-app"
    ln -s ../libexec/herdr-desktop/herdr-app "$out/bin/herdr-app"

    install -Dm644 app/herdr-app/herdr-app.svg "$out/share/icons/hicolor/scalable/apps/herdr-app.svg"
    install -Dm644 app/herdr-app/LICENSE "$out/share/doc/herdr-desktop/LICENSE"
    install -Dm644 app/herdr-app/THIRD-PARTY-NOTICES "$out/share/doc/herdr-desktop/THIRD-PARTY-NOTICES"
    install -Dm644 ${desktopItem}/share/applications/herdr-app.desktop "$out/share/applications/herdr-app.desktop"
    runHook postInstall
  '';

  # The app dlopen()s EGL/Vulkan/Wayland (not visible to autoPatchelfHook), so
  # put them on LD_LIBRARY_PATH. NixOS keeps the Vulkan ICDs under
  # /run/opengl-driver/share; add it to XDG_DATA_DIRS so the loader finds them.
  # HERDR_CORE_DIRS + PATH make the bundled core discoverable from a desktop
  # launcher, whose PATH may differ from your shell.
  postFixup = ''
    wrapProgram "$out/bin/herdr-app" \
      --prefix LD_LIBRARY_PATH : ${
        lib.makeLibraryPath [
          libglvnd
          vulkan-loader
          wayland
          libxcb
          libxkbcommon
        ]
      } \
      --suffix LD_LIBRARY_PATH : /run/opengl-driver/lib \
      --suffix XDG_DATA_DIRS : /run/opengl-driver/share \
      --prefix PATH : "$out/bin" \
      --set HERDR_CORE_DIRS "$out/bin"
  '';

  # `nix run .#update-herdr-desktop` is the supported bump path. The script
  # rewrites the [herdr-desktop] section of stupidSuperUnstable.toml and
  # verifies the build.
  passthru.updateScript = ../../../resjar/scripts/update-herdr-desktop.py;

  meta = {
    description = "Herdr desktop app (terminals and coding agents) + herdr-core";
    homepage = "https://herdr.dev";
    license = lib.licenses.asl20;
    platforms = [ "x86_64-linux" ];
    mainProgram = "herdr-app";
  };
})
