# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: Ollama backend: service config, per-model num_ctx aliases, CPU sidecar.
# -=-=-=-=-=-=-=-=-=-=-=
# Consumes the backend-agnostic `sysset.ai.models` map. Enabled per host with
# `sysset.ai.ollama.enable`. For per-model context, each model becomes an alias
# `<nickname>:latest` with a `PARAMETER num_ctx` baked into a generated
# Modelfile. `target = "cpu"` models are pulled/served by a separate CPU Ollama
# instance (its own port + store), keeping the GPU free for the main model.

{
  config,
  lib,
  pkgs,
  ...
}:

let
  aiCfg = config.sysset.ai;
  cfg = aiCfg.ollama;

  ollamaPackage =
    if cfg.gpu == "rocm" then
      pkgs.ollama-rocm
    else if cfg.gpu == "cuda" then
      pkgs.ollama-cuda
    else if cfg.gpu == "vulkan" then
      pkgs.ollama-vulkan
    else
      pkgs.ollama-cpu;

  gpuModels = lib.filterAttrs (_: model: model.target == "gpu") aiCfg.models;
  cpuModels = lib.filterAttrs (_: model: model.target == "cpu") aiCfg.models;
  gpuSources = lib.unique (lib.mapAttrsToList (_: model: model.source) gpuModels);
  cpuSources = lib.unique (lib.mapAttrsToList (_: model: model.source) cpuModels);

  ollamaHost = "http://127.0.0.1:${toString aiCfg.port}";
  cpuHost = "http://127.0.0.1:${toString cfg.cpu.port}";

  mkAliasCalls =
    target:
    lib.concatStringsSep "\n" (
      lib.mapAttrsToList (
        name: model:
        "create_alias ${
          lib.escapeShellArg (if target == "cpu" then cpuHost else ollamaHost)
        } ${lib.escapeShellArg model.source} ${lib.escapeShellArg name} ${toString model.num_ctx} \"$STATE/${target}.new\""
      ) (if target == "cpu" then cpuModels else gpuModels)
    );

  gpuAliasCalls = mkAliasCalls "gpu";
  cpuAliasCalls = mkAliasCalls "cpu";
in
{
  options.sysset.ai.ollama = {
    enable = lib.mkEnableOption "Ollama server (multi-GPU capable local LLM backend)";
    gpu = lib.mkOption {
      type = lib.types.enum [
        "rocm"
        "cuda"
        "vulkan"
        "cpu"
      ];
      default = "rocm";
      description = "Ollama GPU backend: rocm (AMD), cuda (NVIDIA), vulkan, or cpu";
    };
    contextLength = lib.mkOption {
      type = lib.types.int;
      default = 32768;
      description = "Global default context length (OLLAMA_CONTEXT_LENGTH). Per-model aliases override it via num_ctx.";
    };
    devices = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Comma-separated GPU UUIDs/indices exposed to Ollama via ROCR_VISIBLE_DEVICES (empty = all detected).";
    };
    keepAlive = lib.mkOption {
      type = lib.types.str;
      default = "30m";
      description = "OLLAMA_KEEP_ALIVE for loaded models.";
    };
    flashAttention = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "OLLAMA_FLASH_ATTENTION. Required for a quantized KV cache.";
    };
    kvCache = lib.mkOption {
      type = lib.types.enum [
        "f16"
        "q8_0"
        "q4_0"
      ];
      default = "q4_0";
      description = "OLLAMA_KV_CACHE_TYPE. q4_0 is the long-context default on 16GB cards.";
    };
    maxLoadedModels = lib.mkOption {
      type = lib.types.int;
      default = 1;
      description = "OLLAMA_MAX_LOADED_MODELS; keep at 1 on a small GPU.";
    };
    numParallel = lib.mkOption {
      type = lib.types.int;
      default = 1;
      description = "OLLAMA_NUM_PARALLEL; each slot multiplies KV-cache memory.";
    };
    activeModels = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      description = "Resolved GPU model sources (read-only).";
    };

    cpu = {
      enable = lib.mkEnableOption "a second, CPU-only Ollama instance for small models";
      port = lib.mkOption {
        type = lib.types.port;
        default = 11435;
        description = "CPU sidecar port (the GPU instance stays on ai.port).";
      };
      modelsDir = lib.mkOption {
        type = lib.types.str;
        default = "/var/lib/ollama-cpu/models";
        description = "Separate model store for the sidecar (do not share the GPU store).";
      };
      keepAlive = lib.mkOption {
        type = lib.types.str;
        default = "1h";
        description = "OLLAMA_KEEP_ALIVE for the sidecar.";
      };
      contextLength = lib.mkOption {
        type = lib.types.int;
        default = 32768;
        description = "OLLAMA_CONTEXT_LENGTH for the sidecar.";
      };
    }; # end of ollama.cpu
  }; # end of ollama options

  config = lib.mkIf (aiCfg.enable && cfg.enable) {
    services.ollama = {
      enable = true;
      package = ollamaPackage;
      inherit (aiCfg) host port;
      openFirewall = lib.mkIf (aiCfg.host == "0.0.0.0") true;
      loadModels = gpuSources;
      syncModels = false; # pruning is manual (jai prune); auto-prune deletes aliases
      environmentVariables = {
        OLLAMA_CONTEXT_LENGTH = toString cfg.contextLength;
        OLLAMA_KEEP_ALIVE = cfg.keepAlive;
        OLLAMA_MAX_LOADED_MODELS = toString cfg.maxLoadedModels;
        OLLAMA_NUM_PARALLEL = toString cfg.numParallel;
      }
      // lib.optionalAttrs cfg.flashAttention {
        OLLAMA_FLASH_ATTENTION = "1";
      }
      // lib.optionalAttrs (cfg.kvCache != "f16") {
        OLLAMA_KV_CACHE_TYPE = cfg.kvCache;
      }
      // lib.optionalAttrs (cfg.gpu == "rocm" && cfg.devices != "") {
        ROCR_VISIBLE_DEVICES = cfg.devices;
      };
    }; # end of ollama config

    systemd.services.ollama.serviceConfig = {
      SupplementaryGroups = lib.mkForce [
        "render"
        "video"
      ];
    };
    boot.initrd.kernelModules = lib.mkIf (cfg.gpu == "rocm") [ "amdgpu" ];
    sysset.ai.ollama.activeModels = gpuSources;

    # [aliases] per-model num_ctx wrappers (FROM <source> + PARAMETER num_ctx).
    # Each alias polls for its source; no RemainAfterExit so a loader restart
    # re-runs it. Missing sources are skipped, never fatal.
    systemd.services.ollama-model-aliases = lib.mkIf (aiCfg.models != { }) {
      description = "Create/update Ollama model aliases with per-model num_ctx";
      wantedBy = [
        "ollama.service"
        "ollama-model-loader.service"
      ]
      ++ lib.optional cfg.cpu.enable "ollama-cpu-model-loader.service";
      after = [
        "ollama.service"
        "ollama-model-loader.service"
      ]
      ++ lib.optional cfg.cpu.enable "ollama-cpu-model-loader.service";
      bindsTo = [ "ollama.service" ];
      restartTriggers = [ (builtins.toJSON aiCfg.models) ];
      path = [
        ollamaPackage
        pkgs.coreutils
        pkgs.gnugrep
        pkgs.gawk
      ];
      serviceConfig = {
        Type = "oneshot";
        StateDirectory = "ollama-aliases";
      };
      script = ''
        set -eu
        OLLAMA_BIN=${ollamaPackage}/bin/ollama
        STATE=/var/lib/ollama-aliases
        mkdir -p "$STATE"

        export OLLAMA_HOST=${lib.escapeShellArg ollamaHost}
        tries=0
        until "$OLLAMA_BIN" list >/dev/null 2>&1; do
          tries=$((tries + 1))
          [ "$tries" -ge 60 ] && break
          sleep 1
        done

        create_alias() {
          host="$1"
          source="$2"
          name="$3"
          ctx="$4"
          manifest="$5"
          export OLLAMA_HOST="$host"
          tries=0
          until "$OLLAMA_BIN" list 2>/dev/null | awk 'NR > 1 {print $1}' | grep -qxF "$source"; do
            tries=$((tries + 1))
            if [ "$tries" -ge 360 ]; then
              echo "skip (source not pulled after wait): $source"
              return 0
            fi
            sleep 5
          done
          modelfile="$(mktemp)"
          printf 'FROM %s\nPARAMETER num_ctx %s\n' "$source" "$ctx" > "$modelfile"
          echo "alias: $source -> $name (num_ctx=$ctx)"
          "$OLLAMA_BIN" create "$name" -f "$modelfile"
          rm -f "$modelfile"
          echo "$name" >> "$manifest"
        }

        : > "$STATE/gpu.new"
        ${gpuAliasCalls}
        if [ -f "$STATE/gpu.txt" ]; then
          export OLLAMA_HOST=${lib.escapeShellArg ollamaHost}
          while IFS= read -r old; do
            [ -z "$old" ] && continue
            if ! grep -qxF "$old" "$STATE/gpu.new"; then
              echo "prune alias: $old"
              "$OLLAMA_BIN" rm "$old" || true
            fi
          done < "$STATE/gpu.txt"
        fi
        sort -u "$STATE/gpu.new" > "$STATE/gpu.txt"

        ${lib.optionalString cfg.cpu.enable ''
          : > "$STATE/cpu.new"
          ${cpuAliasCalls}
          if [ -f "$STATE/cpu.txt" ]; then
            export OLLAMA_HOST=${lib.escapeShellArg cpuHost}
            while IFS= read -r old; do
              [ -z "$old" ] && continue
              if ! grep -qxF "$old" "$STATE/cpu.new"; then
                echo "prune alias: $old"
                "$OLLAMA_BIN" rm "$old" || true
              fi
            done < "$STATE/cpu.txt"
          fi
          sort -u "$STATE/cpu.new" > "$STATE/cpu.txt"
        ''}
      '';
    };

    # Run alias creation when the GPU pull list finishes.
    systemd.services.ollama-model-loader = lib.mkIf (gpuSources != [ ]) {
      onSuccess = [ "ollama-model-aliases.service" ];
    };

    # [cpu sidecar] separate store/port so it never competes for VRAM.
    systemd.services.ollama-cpu = lib.mkIf cfg.cpu.enable {
      description = "Ollama CPU sidecar (small models, separate store)";
      wantedBy = [ "multi-user.target" ];
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      path = [ pkgs.ollama-cpu ];
      environment = {
        HOME = "/var/lib/ollama-cpu";
        OLLAMA_HOST = "127.0.0.1:${toString cfg.cpu.port}";
        OLLAMA_MODELS = cfg.cpu.modelsDir;
        OLLAMA_CONTEXT_LENGTH = toString cfg.cpu.contextLength;
        OLLAMA_KEEP_ALIVE = cfg.cpu.keepAlive;
        OLLAMA_MAX_LOADED_MODELS = "1";
        OLLAMA_NUM_PARALLEL = "1";
      };
      serviceConfig = {
        ExecStart = "${pkgs.ollama-cpu}/bin/ollama serve";
        StateDirectory = "ollama-cpu";
        DynamicUser = true;
        Restart = "on-failure";
        RestartSec = "5s";
      };
    };

    systemd.services.ollama-cpu-model-loader = lib.mkIf (cfg.cpu.enable && cpuSources != [ ]) {
      description = "Pull Ollama CPU sidecar models";
      wantedBy = [ "ollama-cpu.service" ];
      after = [
        "ollama-cpu.service"
        "network-online.target"
      ];
      wants = [ "network-online.target" ];
      bindsTo = [ "ollama-cpu.service" ];
      onSuccess = [ "ollama-model-aliases.service" ];
      path = [
        pkgs.ollama-cpu
        pkgs.coreutils
      ];
      environment = {
        HOME = "/var/lib/ollama-cpu";
        OLLAMA_HOST = "http://127.0.0.1:${toString cfg.cpu.port}";
        OLLAMA_MODELS = cfg.cpu.modelsDir;
      };
      serviceConfig = {
        Type = "oneshot";
        Restart = "on-failure";
        RestartSec = "5s";
      };
      script = ''
        ${lib.concatMapStringsSep "\n" (
          source: "${pkgs.ollama-cpu}/bin/ollama pull ${lib.escapeShellArg source}"
        ) cpuSources}
      '';
    };
  }; # end of ollama config
}
