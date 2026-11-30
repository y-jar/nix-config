# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: chat apps: discord + halloy packages per-toggle.
# -=-=-=-=-=-=-=-=-=-=-=
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  cfg = config.usrset.chatApps;

  # discord + vesktop from unstable (pinned to nixpkgs-unstable).
  # discord is unfree: instantiate unstable with this host's unfree decision,
  # since legacyPackages ignores nixpkgs.config.allowUnfree.
  unstablePkgs = import inputs.nixpkgsUnstable {
    inherit (pkgs.stdenv.hostPlatform) system;
    config.allowUnfree = config.usrset.system.unfree;
  };

  # chat app packages, gated per usrset.chatApps toggle
  chatPackages =
    lib.optionals (cfg.enable && cfg.discord.enable) [
      unstablePkgs.discord
      unstablePkgs.vesktop
    ]
    ++ lib.optionals (cfg.enable && cfg.halloy.enable) [ pkgs.halloy ];
in
{
  config = {
    packages = chatPackages; # end of packages
  }; # end of config
}
