# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: llama.cpp router backend (sysset.ai.llama options + service config).
# -=-=-=-=-=-=-=-=-=-=-=
# Consumes the backend-agnostic `sysset.ai.models` map and renders a
# `llama-server --models-preset` INI via services.llama-cpp.settings.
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
  inputs,
  ...
}:

let
  aiCfg = config.sysset.ai;
  cfg = aiCfg.llama;

  unstablePkgs = inputs.nixpkgsUnstable.legacyPackages.${pkgs.stdenv.hostPlatform.system};

  llamaPinned = import ./llama-pinned.nix {
    inherit lib;
    inherit unstablePkgs;
    pinned = (builtins.fromTOML (builtins.readFile ../../../stupidSuperUnstable.toml)).llama-cpp;
  };

  llamaPackage =
    if cfg.pinned then
      if cfg.gpu == "rocm" then
        llamaPinned.rocm
      else if cfg.gpu == "cuda" then
        llamaPinned.cuda
      else if cfg.gpu == "vulkan" then
        llamaPinned.vulkan
      else
        llamaPinned.cpu
    else if cfg.gpu == "rocm" then
      pkgs.llama-cpp-rocm
    else if cfg.gpu == "cuda" then
      pkgs.llama-cpp-cuda
    else if cfg.gpu == "vulkan" then
      pkgs.llama-cpp-vulkan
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
    }
    // lib.optionalAttrs (model.kvCacheK != null) {
      "cache-type-k" = model.kvCacheK;
    }
    // lib.optionalAttrs (model.kvCacheV != null) {
      "cache-type-v" = model.kvCacheV;
    }
    // lib.optionalAttrs (model.flashAttn != null) {
      "flash-attn" = if model.flashAttn then "on" else "off";
    }
    // lib.optionalAttrs (model.mmap != null) {
      mmap = if model.mmap then "1" else "0";
    }
    // lib.optionalAttrs (model.overrideTensor != null) {
      "override-tensor" = model.overrideTensor;
    }
    // lib.optionalAttrs (model.batchSize != null) {
      "batch-size" = model.batchSize;
    }
    // lib.optionalAttrs (model.ubatchSize != null) {
      "ubatch-size" = model.ubatchSize;
    }
    // lib.optionalAttrs (model.loadMode != null) {
      "load-mode" = model.loadMode;
    }
    // lib.optionalAttrs (model.specType != null) {
      "spec-type" = model.specType;
    }
    // lib.optionalAttrs (model.specDraftNMax != null) {
      "spec-draft-n-max" = model.specDraftNMax;
    }
    // lib.optionalAttrs (model.reasoningEffort != null) {
      "reasoning-effort" = model.reasoningEffort;
    }
    // lib.optionalAttrs (model.reasoningBudget != null) {
      "reasoning-budget" = model.reasoningBudget;
    }
    // lib.optionalAttrs (model.reasoningBudgetMessage != null) {
      "reasoning-budget-message" = model.reasoningBudgetMessage;
    }
    // lib.optionalAttrs (model.reasoningPreserve != null) {
      "reasoning-preserve" = if model.reasoningPreserve then "true" else "false";
    };

  gpuModels = lib.filterAttrs (_: model: model.target == "gpu") aiCfg.models;
  cpuModels = lib.filterAttrs (_: model: model.target == "cpu") aiCfg.models;
  gpuPresets = lib.mapAttrs presetFor gpuModels;
  cpuPresets = lib.mapAttrs presetFor cpuModels;

  cpuPresetFile = pkgs.writeText "llama-models-cpu.ini" (lib.generators.toINI { } cpuPresets);

  # 26.11: services.llama-cpp.modelsPreset (attrset) is gone; settings
  # takes a path to an INI file (settings.models-preset), same pattern as
  # the CPU sidecar.
  gpuPresetFile = pkgs.writeText "llama-models-gpu.ini" (lib.generators.toINI { } gpuPresets);

  # 26.11: services.llama-cpp.extraFlags is gone; flags now live in
  # services.llama-cpp.settings (freeform attrset -> llama-server CLI).
  gpuDevice =
    if cfg.gpu == "rocm" then
      "ROCm0"
    else if cfg.gpu == "cuda" then
      "CUDA0"
    else if cfg.gpu == "vulkan" then
      "Vulkan0"
    else
      null;

  # The dGPU/KFD nodes can appear after systemd starts the router at boot;
  # --device validation would fail and RestartSec would leave the router down
  # for minutes. Wait in the service's own context until the device is usable.
  gpuWaitScript = pkgs.writeShellScript "llama-cpp-gpu-wait" ''
    export PATH=${lib.makeBinPath [ pkgs.coreutils pkgs.gnugrep ]}:$PATH
    i=0
    while [ "$i" -lt 60 ]; do
      if ${llamaPackage}/bin/llama-server --list-devices 2>/dev/null | grep -q "${gpuDevice}"; then
        exit 0
      fi
      sleep 1
      i=$((i + 1))
    done
    echo "llama-cpp: ${gpuDevice} not available after 60s" >&2
    exit 1
  '';

  # Copy already-downloaded CPU model repos from the GPU service cache so the
  # sidecar does not re-fetch them. The `+` ExecStartPre prefix runs as root;
  # systemd has already created/chowned the sidecar cache dir by then.
  cpuCacheSeed = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (
      _: model:
      let
        ref = lib.removePrefix "hf.co/" model.source;
        repo = lib.head (lib.splitString ":" ref);
        folder = "models--" + lib.replaceStrings [ "/" ] [ "--" ] repo;
      in
      ''
        src=/var/cache/llama-cpp/${folder}
        dst=/var/cache/llama-cpp-cpu/${folder}
        if [ -d "$src" ] && [ ! -e "$dst" ]; then
          cp -a "$src" "$dst.seed"
          chown -R --reference=/var/cache/llama-cpp-cpu "$dst.seed"
          mv "$dst.seed" "$dst"
        fi
      ''
    ) cpuModels
  );

  cpuSeedScript = pkgs.writeShellScript "llama-cpp-cpu-seed" cpuCacheSeed;
in
{
  options.sysset.ai.llama = {
    enable = lib.mkEnableOption "local llama.cpp router backend";
    pinned = lib.mkEnableOption "llama.cpp from the pinned master rev (stupidSuperUnstable.toml) instead of the stable 26.05 package";
    gpu = lib.mkOption {
      type = lib.types.enum [
        "rocm"
        "cuda"
        "vulkan"
        "cpu"
      ];
      default = "rocm";
      description = "llama.cpp GPU backend: rocm (AMD), cuda (NVIDIA), vulkan (Intel/AMD), or cpu.";
    };
    sleepIdleSeconds = lib.mkOption {
      type = lib.types.int;
      default = 3600;
      description = "llama.cpp --sleep-idle-seconds: sleep mode after this many idle seconds (frees RAM/VRAM, reloads on next request); -1 disables.";
    };
    cpu = {
      enable = lib.mkEnableOption "a second, CPU-only llama.cpp router for small models";
      port = lib.mkOption {
        type = lib.types.port;
        default = 11435;
        description = "CPU sidecar port; the GPU router stays on sysset.ai.port.";
      };
      threads = lib.mkOption {
        type = lib.types.int;
        default = 6;
        description = "llama.cpp -t/-tb for the CPU sidecar (the GPU router keeps its default).";
      };
    };
  }; # end of llama options

  config = lib.mkIf (aiCfg.enable && cfg.enable) {
    users.groups.llama-cpp-cpu = { };
    users.users.llama-cpp-cpu = {
      isSystemUser = true;
      group = "llama-cpp-cpu";
      description = "llama.cpp CPU sidecar";
    };

    services.llama-cpp = {
      enable = true;
      package = llamaPackage;
      openFirewall = lib.mkIf (aiCfg.host == "0.0.0.0") true;
      # Per-model ctx/ngl live in the presets; do not pin -ngl here (CLI wins).
      # One model at a time on 16GB: n-cpu-moe/ngl overrides disable --fit, so a
      # second heavy model cannot be fitted and would OOM instead of evicting.
      settings = {
        inherit (aiCfg) host port;
        models-preset = gpuPresetFile;
        models-max = 1;
        parallel = 1;
        device = gpuDevice;
        sleep-idle-seconds = cfg.sleepIdleSeconds;
      };
    }; # end of llama-cpp config

    systemd.services.llama-cpp.serviceConfig = {
      SupplementaryGroups = [
        "render"
        "video"
      ];
      RestartSec = lib.mkForce 5;
      ExecStartPre = lib.optionals (gpuDevice != null) [ "${gpuWaitScript}" ];
      # Restrict ROCm to the first (d)GPU; an iGPU without a precompiled kernel
      # can otherwise split the model and hang.
      Environment =
        if cfg.gpu == "rocm" then
          [ "ROCR_VISIBLE_DEVICES=0" ]
        else if cfg.gpu == "vulkan" then
          [ "VK_ICD_FILENAMES=/run/opengl-driver/share/vulkan/icd.d/intel_icd.x86_64.json" ]
        else
          [ ];
      # llama-server's `--fit` needs /proc/meminfo; the nixpkgs module hides it.
      ProcSubset = lib.mkForce "all";
    };

    # CPU-only sidecar: small models on a separate port/cache, so a gemma
    # request never evicts the GPU master and never touches VRAM. A static
    # user (not DynamicUser) lets the root seed step read the GPU service's
    # private cache.
    systemd.services.llama-cpp-cpu = lib.mkIf (cfg.cpu.enable && cpuModels != { }) {
      description = "llama.cpp CPU sidecar (small models)";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];
      path = [
        pkgs.bash
        pkgs.coreutils
      ];
      serviceConfig = {
        Type = "idle";
        ExecStartPre = [ "+${cpuSeedScript}" ];
        ExecStart =
          "${llamaPackage}/bin/llama-server"
          + " --host 127.0.0.1"
          + " --port ${toString cfg.cpu.port}"
          + " --models-preset ${cpuPresetFile}"
          + " --models-max 1"
          + " --parallel 1"
          + " --threads ${toString cfg.cpu.threads}"
          + " --threads-batch ${toString cfg.cpu.threads}"
          + " --sleep-idle-seconds ${toString cfg.sleepIdleSeconds}"
          + " --device none";
        WorkingDirectory = "/var/lib/llama-cpp-cpu";
        StateDirectory = "llama-cpp-cpu";
        CacheDirectory = "llama-cpp-cpu";
        Environment = [ "LLAMA_CACHE=/var/cache/llama-cpp-cpu" ];
        User = "llama-cpp-cpu";
        Group = "llama-cpp-cpu";
        Restart = "on-failure";
        RestartSec = 5;
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectHome = true;
        ProtectSystem = "strict";
      };
    };
  }; # end of llama-cpp config
}
