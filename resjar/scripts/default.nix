# goal: flake apps for updating pinned package sources (resjar/scripts).
{
  writeShellApplication,
  python3,
  nix,
}:
let
  mkUpdateScript =
    name: script:
    writeShellApplication {
      inherit name;
      runtimeInputs = [
        python3
        nix
      ];
      text = ''
        exec python3 ${script} "$@"
      '';
    };

  update-vesktop = mkUpdateScript "update-vesktop" ./update-vesktop.py;
  update-herdr-desktop = mkUpdateScript "update-herdr-desktop" ./update-herdr-desktop.py;
in
{
  update = writeShellApplication {
    name = "update";
    runtimeInputs = [
      python3
      nix
    ];
    text = ''
      export VESKTOP_UPDATE_SCRIPT="${./update-vesktop.py}"
      export HERDR_UPDATE_SCRIPT="${./update-herdr-desktop.py}"
      exec python3 ${./update.py} "$@"
    '';
  };

  inherit update-vesktop update-herdr-desktop;
}
