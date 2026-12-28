# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: jarwalls: my wallhaven.cc browser/formatter.
# -=-=-=-=-=-=-=-=-=-=-=
# Single toggle (usrset.jarwalls.enable); the package comes with it.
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
  config = lib.mkIf cfg.jarwalls.enable {
    packages = [
      inputs.jarwalls.packages.${pkgs.stdenv.hostPlatform.system}.jarwalls
    ];
  };
}