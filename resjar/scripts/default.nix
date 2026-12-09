# goal: flake apps for updating pinned package sources (resjar/scripts).
{
  writeShellApplication,
  python3,
  nix,
  runCommand,
}:
let
  # One store dir with every updater + the shared tomlutil module, so the
  # scripts can import each other no matter how they are invoked.
  scriptsDir = runCommand "update-scripts" { } ''
    mkdir -p $out
    cp ${./update.py} $out/update.py
    cp ${./update-vesktop.py} $out/update-vesktop.py
    cp ${./update-herdr-desktop.py} $out/update-herdr-desktop.py
    cp ${./update-llama.py} $out/update-llama.py
    cp ${./tomlutil.py} $out/tomlutil.py
  '';

  mkUpdateScript =
    name: script:
    writeShellApplication {
      inherit name;
      runtimeInputs = [
        python3
        nix
      ];
      text = ''
        exec python3 ${scriptsDir}/${script} "$@"
      '';
    };

  update-vesktop = mkUpdateScript "update-vesktop" "update-vesktop.py";
  update-herdr-desktop = mkUpdateScript "update-herdr-desktop" "update-herdr-desktop.py";
  update-llama = mkUpdateScript "update-llama" "update-llama.py";
in
{
  update = writeShellApplication {
    name = "update";
    runtimeInputs = [
      python3
      nix
    ];
    text = ''
      export VESKTOP_UPDATE_SCRIPT="${scriptsDir}/update-vesktop.py"
      export HERDR_UPDATE_SCRIPT="${scriptsDir}/update-herdr-desktop.py"
      export LLAMA_UPDATE_SCRIPT="${scriptsDir}/update-llama.py"
      exec python3 ${scriptsDir}/update.py "$@"
    '';
  };

  inherit update-vesktop update-herdr-desktop update-llama;
}
