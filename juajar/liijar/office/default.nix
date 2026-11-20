# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: office: libreoffice + pandoc + projectlibre (jupyter comes from liijar/python).
# -=-=-=-=-=-=-=-=-=-=-=
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.usrset.office;
in
{
  config = lib.mkIf cfg.enable {
    packages = [
      pkgs.libreoffice # LibreOffice office suite
      pkgs.hunspell # Spellchecker
      pkgs.hunspellDicts.en_US # Hunspell dictionary for English (United States) from Wordlist
      # pkgs.hunspellDicts.en_GB #
      # [Technical Writing]
      pkgs.texliveFull # texliveFull points to texlive.combined.scheme-full
      pkgs.pandoc # Conversion between documentation formats
      pkgs.projectlibre # Project-Management Software similar to MS-Project
    ]; # end of packages
  }; # end of config
}
