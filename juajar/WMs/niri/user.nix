# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: Niri KDL config generation.
# -=-=-=-=-=-=-=-=-=-=-=
# =-=-=[niri] =-=-=
# Copies the KDL config files (from juajar/WMs/niri, shared with the
# old home-manager side). The desktop shell spawn + launcher/settings binds are
# gated on usrset.niri.{shelljar,noctalia}.enable (mirrors the old home-manager
# config). Mod+D launcher follows the desktop shell: shelljar -> noctalia -> fuzzel.
# =-=-=[end niri] =-=-=

{
  config,
  lib,
  pkgs,
  inputs,
  hostnm,
  ...
}:
let
  hjm = config.usrset;
  p = config.usrset.theming.colors; # gruvbox palette

  wmlib = import ../lib.nix;
  kdlDir = ./.; # the niri kdl files live next to this module

  # [select host-specific input file] (falls back to 0-unknown.kdl)
  targetKdlSource = wmlib.hostInput {
    dir = kdlDir;
    host = hostnm;
    ext = "kdl";
  };

  shelljarEnabled = hjm.niri.shelljar.enable or false;
  noctaliaEnabled = hjm.niri.noctalia.enable or false;
  jarulEnabled = hjm.jarul.enable or false;

  # exact settings bind line in the static file that gets swapped per shell
  # (double-quoted + leading spaces: ''-strings strip indentation and would
  # never match the indented static line, silently no-op'ing the swap)
  # 26.11: noctalia-shell removed from nixpkgs; v5 uses `noctalia msg <cmd>`.
  sLine = "    Mod+S hotkey-overlay-title=\"Toggle Noctalia [S]ettings\" { spawn \"noctalia\" \"msg\" \"settings-toggle\"; }";

  # exact browser bind line swapped to the per-host preferred browser.
  bLine = "    Mod+B hotkey-overlay-title=\"Open [B]rowser\" { spawn \"librewolf\"; }";
  browserRaw = hjm.browsers.default or "firefox";
  # VPN bypass is handled by the Mullvad shim dir from liijar/mullvad.
  browserBind = "    Mod+B hotkey-overlay-title=\"Open [B]rowser\" { spawn \"${browserRaw}\"; }";

  # exact Mod+D launcher line swapped per shell.
  dLine = "    Mod+D hotkey-overlay-title=\"[D]isplay Launcher (shelljar)\" { spawn-sh \"shjctl toggleLauncher $(niri msg -j focused-output | jq -r .name)\"; }";
  dShellBind = dLine; # shelljar launcher
  dNoctaliaBind = "    Mod+D hotkey-overlay-title=\"[D]isplay Noctalia Launcher\" { spawn \"noctalia\" \"msg\" \"panel-toggle\" \"launcher\"; }";
  dFuzzelBind = "    Mod+D hotkey-overlay-title=\"[D]isplay Launcher (fuzzel)\" { spawn \"fuzzel\"; }";
  # jarul wins Mod+D when enabled (it is the main launcher); shelljar/noctalia
  # keep their other binds but lose the launcher position.
  dJarulBind = "    Mod+D hotkey-overlay-title=\"[D]isplay Launcher (jarul)\" { spawn \"jarul\"; }";
  launcherBind =
    if jarulEnabled then
      dJarulBind
    else if shelljarEnabled then
      dShellBind
    else if noctaliaEnabled then
      dNoctaliaBind
    else
      dFuzzelBind;

  shellBindS =
    if shelljarEnabled then
      "    Mod+S hotkey-overlay-title=\"Toggle [S]helljar Control Center\" { spawn-sh \"shjctl toggleControlCenter $(niri msg -j focused-output | jq -r .name)\"; }"
    else if noctaliaEnabled then
      sLine
    else
      "    // Mod+S: no desktop shell enabled";

  generatedBindings =
    lib.replaceStrings [ sLine bLine dLine ] [ shellBindS browserBind launcherBind ]
      (builtins.readFile (kdlDir + "/bindings.kdl"));

  # base.kdl with the hardcoded catppuccin-era colors swapped for the palette
  baseKdl = pkgs.writeText "niri-base.kdl" (
    lib.replaceStrings
      [
        "#5F7CB8"
        "#ffc87f"
        "#9b0000"
        "#505050"
        "#1e1e2e"
      ]
      [
        p.accent
        p.accentBright
        p.red
        p.bg4
        p.bg1
      ]
      (builtins.readFile (kdlDir + "/base.kdl"))
  );

  generatedStartups =
    builtins.readFile (kdlDir + "/startups.kdl")
    + lib.concatMapStringsSep "" (c: "spawn-at-startup \"${c}\"\n") config.usrset.system.autostart
    + lib.optionalString shelljarEnabled ''
      spawn-at-startup "shelljar"
      // desktop shell (quickshell island shell) spawned by WMs/niri
    ''
    + lib.optionalString (noctaliaEnabled && !shelljarEnabled) ''
      spawn-at-startup "noctalia"
      // desktop shell spawned by WMs/niri
    '';

  # audio channel pinning, generated if the audio addon is enabled.
  generatedStartupsAudio = lib.optionalString (config.usrset.system.audioAddon) ''
    spawn-at-startup "qpwgraph"
    // Pin the jar-audio hub as default sink/source so "Desktop audio" streams
    // (discord, obs) always capture jar-cap.monitor = the full mix. Retries until
    // pipewire is up, so it survives reboots and sink re-plugs. Weird stuff
    spawn-sh-at-startup "until pactl info | grep -q 'Default Sink: jar-cap'; do pactl set-default-sink jar-cap; sleep 1; done"
    spawn-sh-at-startup "until pactl info | grep -q 'Default Source: mic-out'; do pactl set-default-source mic-out; sleep 1; done"
  '';
in
{

  config = lib.mkIf hjm.niri.enable {
    packages = [
      # niri packages (folded from hjmbin/packages.nix bucket)
      pkgs.wayshot
      pkgs.wl-clipboard
      pkgs.wlr-randr
      pkgs.playerctl
      pkgs.brightnessctl
      pkgs.libnotify
      pkgs.dunst
      pkgs.grim
      pkgs.slurp
      pkgs.wf-recorder
      pkgs.woomer # boomer-inspired Wayland zoom lens (bindings.kdl Mod+Z)
    ]
    # install the desktop shell exactly when it would be spawned
    ++ lib.optionals shelljarEnabled [
      inputs.shelljar.packages.${pkgs.stdenv.hostPlatform.system}.default # spawned by generatedStartups when shelljar is the shell
    ]
    ++ lib.optionals (noctaliaEnabled && !shelljarEnabled) [
      pkgs.noctalia # v5 desktop shell; spawned by generatedStartups when noctalia is the shell
    ];
    files = {
      ".config/niri/config.kdl".source = kdlDir + "/config.kdl";
      ".config/niri/base.kdl".source = baseKdl;
      ".config/niri/bindings.kdl".source = pkgs.writeText "niri-bindings.kdl" generatedBindings;
      ".config/niri/rules.kdl".source = kdlDir + "/rules.kdl";
      ".config/niri/startups.kdl".source = pkgs.writeText "niri-startups.kdl" generatedStartups;
      ".config/niri/startups-audio.kdl".source =
        pkgs.writeText "niri-startups-audio.kdl" generatedStartupsAudio;
      ".config/niri/host-inputs.kdl".source = targetKdlSource;
    };
  }; # end of config
}
