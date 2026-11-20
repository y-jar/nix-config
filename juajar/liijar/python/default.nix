# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: python: one shared python3 env (jupyter + ipykernel + data libs).
# -=-=-=-=-=-=-=-=-=-=-=
# Nix python packages must live in the SAME interpreter: merging
# pkgs.python313Packages.* and pkgs.jupyter into a profile leaves the jupyter
# kernel unable to import pandas/numpy (no shared site-packages). Build one
# withPackages env here instead; dev/office just toggle what goes in.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.usrset;
  py = pkgs.python3;

  pythonPackages = [
    py.pkgs.ipykernel
  ]
  ++ lib.optionals cfg.office.enable [ py.pkgs.jupyter ]
  ++ lib.optionals (cfg.dev.enable && cfg.dev.python.enable) [
    py.pkgs.pandas
    py.pkgs.matplotlib
  ];

  enabled = cfg.office.enable || (cfg.dev.enable && cfg.dev.python.enable);
in
{
  config = lib.mkIf enabled {
    packages = [ (py.withPackages (_: pythonPackages)) ];
  };
}
