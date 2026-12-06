{
  writeShellApplication,
  python3,
  nix,
}:

writeShellApplication {
  name = "update-herdr-desktop";
  runtimeInputs = [
    python3
    nix
  ];
  text = ''
    exec python3 ${./update-herdr-desktop.py} "$@"
  '';
}
