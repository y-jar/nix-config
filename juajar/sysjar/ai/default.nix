# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: AI backend entry: shared model registry + one file per backend.
# -=-=-=-=-=-=-=-=-=-=-=
#   ./ollama.nix    sysset.ai.ollama.*   (services.ollama, backend "ollama")
#   ./llama-cpp.nix sysset.ai.llama.*    (services.llama-cpp, backend "llama")
#
# `sysset.ai.models` is backend-agnostic: the active backend consumes it.
# Prefer hf.co/<org>/<repo>:<QUANT> sources so llama.cpp can pull them too.
{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ./ollama.nix
    ./llama-cpp.nix
  ];

  options.sysset.ai = {
    enable = lib.mkEnableOption "Enable AI tools (opencode / llama.cpp / ollama / webui)";

    port = lib.mkOption {
      type = lib.types.port;
      default = 11434;
      description = "Port for the local AI backend API (shared by ollama and llama.cpp; only one backend is enabled at a time).";
    };
    host = lib.mkOption {
      type = lib.types.str;
      default = "0.0.0.0";
      description = "Address the local AI backend binds. Use 127.0.0.1 to keep it private.";
    };

    models = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            source = lib.mkOption {
              type = lib.types.str;
              description = "Model source. Prefer `hf.co/<org>/<repo>:<QUANT>` so both ollama and llama.cpp can pull it.";
            };
            num_ctx = lib.mkOption {
              type = lib.types.int;
              description = "Context length for this model.";
            };
            target = lib.mkOption {
              type = lib.types.enum [
                "gpu"
                "cpu"
              ];
              default = "gpu";
              description = "gpu = main engine; cpu = ollama CPU sidecar or llama.cpp ngl=0.";
            };
            moe = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "llama.cpp: keep the MoE expert layers on CPU (n-cpu-moe) and attention/KV on the GPU.";
            };
            nCpuMoe = lib.mkOption {
              type = lib.types.int;
              default = 32;
              description = "llama.cpp --n-cpu-moe value (number of MoE layers with experts in RAM). Only used when moe = true.";
            };
            ngl = lib.mkOption {
              type = lib.types.nullOr lib.types.int;
              default = null;
              description = "llama.cpp --gpu-layers for dense models that should spill: the KV cache plus this many layers stay on the GPU, the rest in RAM. Ignored for MoE (nCpuMoe) and cpu targets.";
            };
            kvCacheK = lib.mkOption {
              type = lib.types.nullOr (lib.types.enum [
                "f16"
                "q8_0"
                "q4_0"
              ]);
              default = null;
              description = "llama.cpp --cache-type-k for this model; null keeps the upstream default (f16).";
            };
            kvCacheV = lib.mkOption {
              type = lib.types.nullOr (lib.types.enum [
                "f16"
                "q8_0"
                "q4_0"
              ]);
              default = null;
              description = "llama.cpp --cache-type-v for this model; non-f16 requires flashAttn = true.";
            };
            flashAttn = lib.mkOption {
              type = lib.types.nullOr lib.types.bool;
              default = null;
              description = "llama.cpp --flash-attn on/off for this model; null leaves it on auto.";
            };
            mmap = lib.mkOption {
              type = lib.types.nullOr lib.types.bool;
              default = null;
              description = "llama.cpp --mmap 1/0 for this model; null keeps the default (on).";
            };
            overrideTensor = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "llama.cpp --override-tensor, e.g. `ple_ngram_embd=CPU` for Qwen4 PLE; null keeps the default placement.";
            };
            batchSize = lib.mkOption {
              type = lib.types.nullOr lib.types.int;
              default = null;
              description = "llama.cpp --batch-size for this model; null keeps the default (2048).";
            };
            ubatchSize = lib.mkOption {
              type = lib.types.nullOr lib.types.int;
              default = null;
              description = "llama.cpp --ubatch-size for this model; null keeps the default (512). Looped/huge graphs need a small value to shrink the compute buffer.";
            };
            loadMode = lib.mkOption {
              type = lib.types.nullOr (
                lib.types.enum [
                  "auto"
                  "none"
                  "mmap"
                ]
              );
              default = null;
              description = "llama.cpp --load-mode for this model; null keeps the default (auto).";
            };
            specType = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "llama.cpp --spec-type for this model, e.g. `draft-mtp` for Qwen4 MTP heads; null disables speculation.";
            };
            specDraftNMax = lib.mkOption {
              type = lib.types.nullOr lib.types.int;
              default = null;
              description = "llama.cpp --spec-draft-n-max for this model; null keeps the default (3).";
            };
            maxTokens = lib.mkOption {
              type = lib.types.nullOr lib.types.int;
              default = null;
              description = "Output token cap advertised to Pi/opencode (thinking + answer). null keeps harness defaults (Pi 16384, opencode 8192).";
            };
            reasoningEffort = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "llama.cpp --reasoning-effort for this model (e.g. `high`, `low`, `off`); null keeps the template default.";
            };
            reasoningBudget = lib.mkOption {
              type = lib.types.nullOr lib.types.int;
              default = null;
              description = "llama.cpp --reasoning-budget: max thinking tokens (-1 unrestricted, 0 immediate end); null keeps the default (-1).";
            };
            reasoningBudgetMessage = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "llama.cpp --reasoning-budget-message injected before the end-of-thinking tag when the budget is exhausted.";
            };
            reasoningPreserve = lib.mkOption {
              type = lib.types.nullOr lib.types.bool;
              default = null;
              description = "llama.cpp --reasoning-preserve: replay earlier reasoning traces in history; null keeps the default (enabled).";
            };
            hfFile = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "llama.cpp hf-file override for repos whose filename does not contain the quant tag.";
            };
            display = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "User-facing name in opencode/Pi. Defaults to the nickname.";
            };
          };
        }
      );
      default = {
        # Compatibility default for hosts that enable a local backend without
        # declaring their own set (matches the old llamaPresets default).
        qwen3p5-9b = {
          source = "hf.co/unsloth/Qwen3.5-9B-GGUF:UD-Q4_K_XL";
          num_ctx = 32768;
        };
      };
      description = ''
        Backend-agnostic model set. The attribute name is the nickname (also the
        ollama tag / llama alias). The active backend pulls its sources and
        exposes them; opencode/Pi read the same list. At most one of
        `ollama.enable` or `llama.enable` should be true.
      '';
    };

    mainModel = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Nickname of the primary model (used as the Pi/opencode default).";
    };
    smallModel = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Nickname of the small/aux model (opencode small_model + explore).";
    };

    webui = {
      enable = lib.mkEnableOption "Open WebUI browser-based chat interface for the local backend";
      port = lib.mkOption {
        type = lib.types.port;
        default = 8080;
        description = "Port for the Open WebUI web interface";
      }; # end of webui port option
    }; # end of webui options
  }; # end of ai options

  config = lib.mkMerge [
    # Only one inference backend may bind the shared port.
    (lib.mkIf config.sysset.ai.enable {
      assertions = [
        {
          assertion = !(config.sysset.ai.ollama.enable && config.sysset.ai.llama.enable);
          message = "sysset.ai.ollama.enable and sysset.ai.llama.enable cannot both be true (shared port).";
        }
      ];
    })
    # Open WebUI (optional, needs a local backend; connects to it on localhost)
    (lib.mkIf (config.sysset.ai.enable && config.sysset.ai.webui.enable) {
      services.open-webui = {
        enable = true;
        host = "0.0.0.0";
        port = config.sysset.ai.webui.port;
        openFirewall = true;
        environment = {
          OPENAI_API_BASE_URL = "http://127.0.0.1:${toString config.sysset.ai.port}/v1";
          OPENAI_API_KEY = "local-backend"; # local backend accepts any API key
          WEBUI_AUTH = "true";
        };
      }; # end of open-webui config
    })
  ]; # end of ai config
}
