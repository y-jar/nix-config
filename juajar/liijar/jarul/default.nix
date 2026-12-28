# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: jarul: my wayland app launcher (grid overlay + weighted fuzzy search).
# -=-=-=-=-=-=-=-=-=-=-=
# Gate: usrset.jarul.enable. Variant: usrset.jarul.variant picks the compiled
# source build (`jarul`) or prebuilt release (`jarul-bin`, x86_64-linux only).
# No dotfiles managed here: jarul seeds ~/.config/jarul/config.toml on first
# run and keeps state under ~/.local/state/jarul. When the toggle is on, the
# Mod+D launcher binds in WMs/{niri,mango,hyprland} yield to jarul (see each WM
# module); fuzzel stays available as the secondary "run an application" bind.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  cfg = config.usrset.jarul;
  system = pkgs.stdenv.hostPlatform.system;
  pkg =
    if cfg.variant == "binary" then
      inputs.jarul.packages.${system}.jarul-bin
        or (throw "jarul binary variant is only available on x86_64-linux; use variant = \"source\"")
    else
      inputs.jarul.packages.${system}.jarul;
in
{
  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.variant != "binary" || system == "x86_64-linux";
        message = "jarul binary variant is only available on x86_64-linux; use variant = \"source\"";
      }
    ];
    packages = [ pkg ];
  };
}
