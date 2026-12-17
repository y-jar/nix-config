# llama.cpp pinned at the [llama-cpp] section of stupidSuperUnstable.toml.
#
# Built on unstable nixpkgs' llama-cpp package (the 0.6.0 definition) with
# master source: the stable 26.05 package (b9190) predates qwen4exp, its
# fused-QKV tensor layout, and the "qwen4" pre-tokenizer. Bump with:
#
#   nix run .#update -- --only llama
{
  lib,
  unstablePkgs,
  pinned,
}:
let
  override = base: base.overrideAttrs (old: {
    version = lib.substring 0 7 pinned.rev;
    src = unstablePkgs.fetchFromGitHub {
      owner = "ggml-org";
      repo = "llama.cpp";
      rev = pinned.rev;
      hash = pinned.srcHash;
    };
    patches = [ ];
    npmRoot = pinned.npmRoot;
    npmDepsHash = pinned.npmDepsHash;
    doCheck = pinned.doCheck;
  });
in
{
  rocm = override unstablePkgs.llama-cpp-rocm;
  cuda = override unstablePkgs.llama-cpp-cuda;
  vulkan = override unstablePkgs.llama-cpp-vulkan;
  cpu = override unstablePkgs.llama-cpp;
}
