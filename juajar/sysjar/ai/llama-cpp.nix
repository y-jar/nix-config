# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: llama.cpp router backend (sysset.ai.llama options + service config).
# -=-=-=-=-=-=-=-=-=-=-=
# Consumes the backend-agnostic `sysset.ai.models` map and renders a
# `llama-server --models-preset` INI via services.llama-cpp.modelsPreset.
# llama-server pulls `hf` refs into /var/cache/llama-cpp on first load.
#
# Per model:
#   ctx-size    = num_ctx
#   hf          = hf.co/<repo>:<QUANT>  (or hf-repo+hf-file when hfFile is set)
#   n-cpu-moe   = keep MoE expert layers in RAM, attention/KV on GPU
#   ngl         = 0 for target = "cpu" (all CPU)
{
  config,
  lib,
  pkgs,
  ...
}:

let
  aiCfg = config.sysset.ai;
  cfg = aiCfg.llama;

  llamaPackage =
    if cfg.gpu == "rocm" then
      pkgs.llama-cpp-rocm
    else if cfg.gpu == "cuda" then
      pkgs.llama-cpp-cuda
    else
      pkgs.llama-cpp;

  parseHf =
    source:
    let
      m = builtins.match "hf\\.co/([^:]+):(.+)" source;
    in
    if m == null then
      throw "sysset.ai.models: llama.cpp requires hf.co/<org>/<repo>:<QUANT> sources (got: ${source})"
    else
      {
        repo = builtins.elemAt m 0;
        quant = builtins.elemAt m 1;
      };

  presetFor =
    nickname: model:
    let
      hf = parseHf model.source;
    in
    {
      alias = nickname;
      "ctx-size" = model.num_ctx;
      # Lazy: load on first request (jai pull / agent use), not at boot.
      jinja = "on";
      "no-mmproj" = "true"; # text-only; skip the HF multimodal probe
    }
    // (
      if model.hfFile != null then
        {
          "hf-repo" = hf.repo;
          "hf-file" = model.hfFile;
        }
      else
        {
          hf = "${hf.repo}:${hf.quant}";
        }
    )
    // lib.optionalAttrs model.moe {
      "n-cpu-moe" = model.nCpuMoe;
    }
    // lib.optionalAttrs (model.ngl != null) {
      ngl = model.ngl;
    }
    // lib.optionalAttrs (model.target == "cpu") {
      ngl = 0;
    };

  presets = lib.mapAttrs presetFor aiCfg.models;
in
{
  options.sysset.ai.llama = {
    enable = lib.mkEnableOption "local llama.cpp router backend";
    gpu = lib.mkOption {
      type = lib.types.enum [
        "rocm"
        "cuda"
        "cpu"
      ];
      default = "rocm";
      description = "llama.cpp GPU backend: rocm (AMD), cuda (NVIDIA), or cpu.";
    };
  }; # end of llama options

  config = lib.mkIf (aiCfg.enable && cfg.enable) {
    services.llama-cpp = {
      enable = true;
      package = llamaPackage;
      inherit (aiCfg) host port;
      openFirewall = lib.mkIf (aiCfg.host == "0.0.0.0") true;
      modelsPreset = presets;
      # Per-model ctx/ngl live in the presets; do not pin -ngl here (CLI wins).
      # One model at a time on 16GB: n-cpu-moe/ngl overrides disable --fit, so a
      # second heavy model cannot be fitted and would OOM instead of evicting.
      extraFlags = [
        "--models-max"
        "1"
        "--parallel"
        "1"
      ];
    }; # end of llama-cpp config

    systemd.services.llama-cpp.serviceConfig = {
      SupplementaryGroups = [
        "render"
        "video"
      ];
      # Restrict ROCm to the first (d)GPU; an iGPU without a precompiled kernel
      # can otherwise split the model and hang.
      Environment = lib.mkIf (cfg.gpu == "rocm") [ "ROCR_VISIBLE_DEVICES=0" ];
      # llama-server's `--fit` needs /proc/meminfo; the nixpkgs module hides it.
      ProcSubset = lib.mkForce "all";
    };
  }; # end of llama-cpp config
}
