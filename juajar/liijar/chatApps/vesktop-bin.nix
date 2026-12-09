# goal: vesktop from the official upstream tarball.
# versions/hashes live in ../../../stupidSuperUnstable.toml ([vesktop]; generated: do not edit).
# bump with: nix run .#update-vesktop
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  wrapGAppsHook3,
  copyDesktopItems,
  makeDesktopItem,
  gtk3,
  glib,
  nspr,
  nss,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  cairo,
  cups,
  dbus,
  expat,
  libdrm,
  libgbm,
  libGL,
  libpulseaudio,
  pipewire,
  systemdLibs,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxrandr,
  pango,
}:
let
  pinned = builtins.fromTOML (builtins.readFile ../../../stupidSuperUnstable.toml);
  sources = pinned.vesktop;
in
stdenv.mkDerivation {
  pname = "vesktop";
  inherit (sources) version;

  src = fetchurl {
    inherit (sources) url hash;
  };

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    wrapGAppsHook3
    copyDesktopItems
  ];

  buildInputs = [
    gtk3
    glib
    nspr
    nss
    alsa-lib
    at-spi2-atk
    at-spi2-core
    cairo
    cups
    dbus
    expat
    libdrm
    libgbm
    libGL
    libpulseaudio
    pipewire
    systemdLibs
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    pango
  ];

  appendRunpaths = [
    "${libGL}/lib"
    "${pipewire}/lib"
  ];

  dontWrapGApps = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib/vesktop $out/bin
    cp -r . $out/lib/vesktop
    chmod +x $out/lib/vesktop/vesktop

    install -Dm644 ${./vesktop.svg} $out/share/icons/hicolor/scalable/apps/vesktop.svg

    runHook postInstall
  '';

  postFixup = ''
    makeShellWrapper $out/lib/vesktop/vesktop $out/bin/vesktop \
      "''${gappsWrapperArgs[@]}" \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations --enable-wayland-ime=true}}" \
      --prefix XDG_DATA_DIRS : "${gtk3}/share/gsettings-schemas/${gtk3.name}/" \
      --prefix LD_LIBRARY_PATH : "${
        lib.makeLibraryPath [
          libpulseaudio
          pipewire
        ]
      }"
  '';

  passthru.updateScript = ../../../resjar/scripts/update-vesktop.py;

  desktopItems = [
    (makeDesktopItem {
      name = "vesktop";
      desktopName = "Vesktop";
      exec = "vesktop %U";
      icon = "vesktop";
      startupWMClass = "Vesktop";
      genericName = "Internet Messenger";
      comment = "Alternative Discord client with Vencord built-in";
      keywords = [
        "discord"
        "vencord"
        "electron"
        "chat"
      ];
      categories = [
        "Network"
        "InstantMessaging"
        "Chat"
      ];
      mimeTypes = [ "x-scheme-handler/discord" ];
    })
  ];

  meta = {
    description = "Alternative Discord client with Vencord built-in";
    homepage = "https://github.com/Vencord/Vesktop";
    changelog = "https://github.com/Vencord/Vesktop/releases/tag/v${sources.version}";
    license = lib.licenses.gpl3Only;
    mainProgram = "vesktop";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
