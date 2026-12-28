# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: jarul: my wayland app launcher (grid overlay + weighted fuzzy search).
# -=-=-=-=-=-=-=-=-=-=-=
# Single toggle (usrset.jarul.enable); the package comes with it. No dotfiles
# managed here: jarul seeds ~/.config/jarul/config.toml on first run and keeps
# state under ~/.local/state/jarul. When the toggle is on, the Mod+D launcher
# binds in WMs/{niri,mango,hyprland} yield to jarul (see each WM module);
# fuzzel stays available as the secondary "run an application" bind.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  cfg = config.usrset;
in
{
  config = lib.mkIf cfg.jarul.enable {
    packages = [
      inputs.jarul.packages.${pkgs.stdenv.hostPlatform.system}.jarul
    ];
  };
}