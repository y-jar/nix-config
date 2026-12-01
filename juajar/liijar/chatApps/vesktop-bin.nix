# goal: vesktop 1.7.2 from the official upstream tarball.
# bump with: nix-update --flake vesktop-bin --url https://github.com/Vencord/Vesktop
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
  version = "1.7.2";
in
stdenv.mkDerivation {
  pname = "vesktop";
  inherit version;

  src = fetchurl {
    url = "https://github.com/Vencord/Vesktop/releases/download/v${version}/vesktop-${version}.tar.gz";
    hash = "sha256-SINz2Vk2AtmRImt1HHA3lnL0QRrgFCx+BLutO9mn1Q4=";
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
      --prefix XDG_DATA_DIRS : "${gtk3}/share/gsettings-schemas/${gtk3.name}/"
  '';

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
    changelog = "https://github.com/Vencord/Vesktop/releases/tag/v${version}";
    license = lib.licenses.gpl3Only;
    mainProgram = "vesktop";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
