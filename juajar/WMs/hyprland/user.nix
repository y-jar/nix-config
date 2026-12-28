# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: Hyprland config entry + host inputs.
# -=-=-=-=-=-=-=-=-=-=-=
# Converted from the old home-manager side: the lua configs are patched the
# same way (browser/shell swap strings) and written directly via hjem files.
{
  lib,
  config,
  hostnm,
  pkgs,
  inputs,
  ...
}:
let
  cfg = config.usrset.hyprland; # hyprland settings
  p = config.usrset.theming.colors; # gruvbox palette
  mkRgba = c: a: "rgba(${builtins.substring 1 6 c}${a})";

  # gruvbox window borders / background (generated from the palette)
  colorsLua = pkgs.writeText "colors.lua" ''
    -- generated from usrset.theming palette (do not hand-edit)
    hl.config({
        general = {
            col = {
                active_border   = "${mkRgba p.accent "77"}",
                inactive_border = "${mkRgba p.bg4 "33"}",
            },
        },
        misc = {
            background_color = "${mkRgba p.bg0 "ff"}",
        },
    })

    hl.window_rule({
        match        = { pin = 1 },
        border_color = "${mkRgba p.accent "AA"} ${mkRgba p.accent "77"}",
    })
  '';

  # host-specific input (falls back to 0-unknown.lua)
  targetLUASource = (import ../lib.nix).hostInput {
    dir = ./.;
    host = hostnm;
    ext = "lua";
  };

  # Desktop shell gating (mirror of the niri/mango modules): shelljar replaces noctalia.
  shelljarEnabled = config.usrset.hyprland.shelljar.enable or false;
  noctaliaEnabled = config.usrset.hyprland.noctalia.enable or false;
  jarulEnabled = config.usrset.jarul.enable or false;

  # strings to swap when shelljar is active
  # 26.11: noctalia-shell removed from nixpkgs; v5 binary is `noctalia`,
  # IPC is `noctalia msg <cmd>` (docs: docs.noctalia.dev/noctalia/v5.6.0/ipc/).
  autostartShell = ''hl.exec_cmd("noctalia")                                          -- shell'';
  autostartShellNew = ''hl.exec_cmd("shelljar")                                        -- shell (quickshell island shell)'';
  varsSuper = ''superShell = "noctalia"'';
  varsSuperNew = ''superShell = "shelljar"'';

  keybindCtrl = ''hl.bind(mainMod .. " + S", hl.dsp.exec_cmd("noctalia msg panel-toggle control-center"))'';
  keybindCtrlNew = ''hl.bind(mainMod .. " + S", hl.dsp.exec_cmd("shjctl toggleControlCenter"))'';
  keybindComma = ''hl.bind(mainMod .. " + comma", hl.dsp.exec_cmd("noctalia msg settings-toggle"))'';
  keybindCommaNew = ''hl.bind(mainMod .. " + comma", hl.dsp.exec_cmd("shjctl close"))'';

  # jarul wins the mod+D launcher bind when enabled (takes it from shelljar).
  varsLauncherPain = ''launcherPain = "shjctl toggleLauncher",'';
  varsLauncherPainNew = ''launcherPain = "jarul",'';

  # Swap the hardcoded preferred browser var to the per-host browser.
  # VPN bypass is handled by the Mullvad shim dir from liijar/mullvad.
  varsBrowser = ''browser = "librewolf"'';
  varsBrowserNew = ''browser = "${config.usrset.browsers.default or "firefox"}"'';

  # [static hl/ files]
  # hjem must never get a dir symlink for hl/ AND files inside it (the children
  # would land in a read-only store dir). So every file under hl/ is written
  # individually; the generated/patched ones are skipped here and written below.
  generatedHl = [
    "autostart.lua"
    "keybinds.lua"
    "vars.lua"
    "colors.lua"
  ];
  mkHlFiles =
    subdir:
    let
      dir = ./hl + subdir;
      entries = builtins.readDir dir;
      regular = lib.filterAttrs (
        name: type: type == "regular" && !(subdir == "" && builtins.elem name generatedHl)
      ) entries;
      nested = lib.filterAttrs (_: type: type == "directory") entries;
    in
    lib.mapAttrs' (
      name: _: lib.nameValuePair ".config/hypr/hl${subdir}/${name}" { source = dir + "/${name}"; }
    ) regular
    // lib.concatMapAttrs (name: _: mkHlFiles "${subdir}/${name}") nested;

  applyJarul = lib.replaceStrings [ varsLauncherPain ] [ varsLauncherPainNew ];
  apply =
    if shelljarEnabled then
      text:
      lib.pipe (applyJarul text) [
        (lib.replaceStrings [ autostartShell ] [ autostartShellNew ])
        (lib.replaceStrings [ varsSuper ] [ varsSuperNew ])
        (lib.replaceStrings [ keybindCtrl ] [ keybindCtrlNew ])
        (lib.replaceStrings [ keybindComma ] [ keybindCommaNew ])
        (lib.replaceStrings [ varsBrowser ] [ varsBrowserNew ])
      ]
    else
      text: lib.replaceStrings [ varsBrowser ] [ varsBrowserNew ] (applyJarul text);
in
{
  config = lib.mkIf cfg.enable {
    files = mkHlFiles "" // {
      ".config/hypr/hyprland.lua".source = ./base.lua; # base linker
      ".config/hypr/hl/autostart.lua".text = apply (builtins.readFile ./hl/autostart.lua);
      ".config/hypr/hl/keybinds.lua".text = apply (builtins.readFile ./hl/keybinds.lua);
      ".config/hypr/hl/vars.lua".text = apply (builtins.readFile ./hl/vars.lua);
      ".config/hypr/hl/colors.lua".source = colorsLua; # palette-generated
      ".config/hypr/host-inputs/input.lua".source = targetLUASource; # host-specific inputs
      # [desktop shell config]
      ".config/shelljar/config.kdl".source = ../shelljar-config.kdl;
    }; # end of files
    packages = [
      pkgs.waypaper # GUI wallpaper setter for Wayland-based window managers
      pkgs.hyprpicker # The mouse-following color picker
      pkgs.woomer # Zoomer application for Wayland inspired by tsoding's boomer
    ]
    # desktop shell binaries
    ++ lib.optionals shelljarEnabled [
      inputs.shelljar.packages.${pkgs.stdenv.hostPlatform.system}.default # my quickshell island shell
    ]
    ++ lib.optionals noctaliaEnabled [
      pkgs.noctalia # noctalia v5 desktop shell
    ];
  }; # end of config
}
