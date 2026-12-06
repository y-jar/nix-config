{ lib, buildGoModule }:

buildGoModule {
  pname = "jai";
  version = "0.1.0";
  src = ./.;
  vendorHash = null; # stdlib only
  meta = {
    description = "Local AI backend inspector/runner (ollama / llama.cpp)";
    mainProgram = "jai";
    license = lib.licenses.mit;
  };
}
