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

  # discord from unstable; vesktop from the official binary tarball.
  # discord is unfree: instantiate unstable with this host's unfree decision,
  # since legacyPackages ignores nixpkgs.config.allowUnfree.
  unstablePkgs = import inputs.nixpkgsUnstable {
    inherit (pkgs.stdenv.hostPlatform) system;
    config.allowUnfree = config.usrset.system.unfree;
  };

  vesktopLatest = pkgs.callPackage ./vesktop-bin.nix { };

  # chat app packages, gated per usrset.chatApps toggle
  chatPackages =
    lib.optionals (cfg.enable && cfg.discord.enable) [
      unstablePkgs.discord
      vesktopLatest
    ]
    ++ lib.optionals (cfg.enable && cfg.halloy.enable) [ pkgs.halloy ];
in
{
  config = {
    packages = chatPackages; # end of packages
  }; # end of config
}
