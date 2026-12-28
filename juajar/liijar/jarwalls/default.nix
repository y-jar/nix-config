# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: jarwalls: my wallhaven.cc browser/formatter.
# -=-=-=-=-=-=-=-=-=-=-=
# Gate: usrset.jarwalls.enable. Variant: usrset.jarwalls.variant picks the
# compiled source build (`jarwalls`) or prebuilt release (`jarwalls-bin`,
# x86_64-linux only).
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  cfg = config.usrset.jarwalls;
  system = pkgs.stdenv.hostPlatform.system;
  pkg =
    if cfg.variant == "binary" then
      inputs.jarwalls.packages.${system}.jarwalls-bin
        or (throw "jarwalls binary variant is only available on x86_64-linux; use variant = \"source\"")
    else
      inputs.jarwalls.packages.${system}.jarwalls;
in
{
  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.variant != "binary" || system == "x86_64-linux";
        message = "jarwalls binary variant is only available on x86_64-linux; use variant = \"source\"";
      }
    ];
    packages = [ pkg ];
  };
}
