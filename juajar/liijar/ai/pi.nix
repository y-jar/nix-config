# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: Pi harness config (~/.pi/agent): models.json + default model.
# -=-=-=-=-=-=-=-=-=-=-=
# Reads the bridge facts (same ones opencode uses). Pi talks OpenAI-compatible
# to the local llama.cpp/ollama server; ids are the nicknames (llama) or
# `<nick>:latest` (ollama). Context comes from each model's num_ctx.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  hjm = config.usrset.ai;
  sys = config.usrset.system;

  aiDefs = sys.aiModelDefs or { };
  backend = sys.aiBackend or "ollama";
  port = sys.aiPort or 11434;
  cpuPort = sys.aiCpuPort or 11435;
  cpuEnabled = sys.aiCpuEnabled or false;

  json = pkgs.formats.json { };

  modelEntry = idOf: _nickname: model: {
    id = idOf _nickname;
    name = model.display;
    contextWindow = model.num_ctx;
  } // lib.optionalAttrs (model.maxTokens != null) {
    maxTokens = model.maxTokens;
  };

  llamaGpuModels = lib.mapAttrsToList (modelEntry (n: n)) (
    lib.filterAttrs (_: m: m.target == "gpu") aiDefs
  );
  llamaCpuModels = lib.mapAttrsToList (modelEntry (n: n)) (
    lib.filterAttrs (_: m: m.target == "cpu") aiDefs
  );
  gpuOllamaModels = lib.mapAttrsToList (modelEntry (n: "${n}:latest")) (
    lib.filterAttrs (_: m: m.target == "gpu") aiDefs
  );
  cpuOllamaModels = lib.mapAttrsToList (modelEntry (n: "${n}:latest")) (
    lib.filterAttrs (_: m: m.target == "cpu") aiDefs
  );

  providers =
    if backend == "llama" then
      {
        local = {
          name = "llama.cpp (local)";
          baseUrl = "http://127.0.0.1:${toString port}/v1";
          api = "openai-completions";
          apiKey = "local"; # dummy; llama-server ignores it, Pi needs it for "usable"
          models = llamaGpuModels;
        };
      }
      // lib.optionalAttrs (cpuEnabled && llamaCpuModels != [ ]) {
        local-cpu = {
          name = "llama.cpp (CPU sidecar)";
          baseUrl = "http://127.0.0.1:${toString cpuPort}/v1";
          api = "openai-completions";
          apiKey = "local"; # dummy
          models = llamaCpuModels;
        };
      }
    else
      {
        local = {
          name = "Ollama (local)";
          baseUrl = "http://127.0.0.1:${toString port}/v1";
          api = "openai-completions";
          apiKey = "local"; # dummy; Ollama ignores it, Pi needs it for "usable"
          models = gpuOllamaModels;
        };
      }
      // lib.optionalAttrs (cpuOllamaModels != [ ]) {
        local-cpu = {
          name = "Ollama (CPU sidecar)";
          baseUrl = "http://127.0.0.1:${toString cpuPort}/v1";
          api = "openai-completions";
          apiKey = "local"; # dummy
          models = cpuOllamaModels;
        };
      };

  findNickname =
    ref:
    if ref == null then
      null
    else if builtins.hasAttr ref aiDefs then
      ref
    else
      let
        matches = lib.filterAttrs (_: m: m.source == ref) aiDefs;
      in
      if matches == { } then null else builtins.head (lib.attrNames matches);

  resolveRef =
    ref:
    let
      nickname = findNickname ref;
    in
    if nickname == null then
      null
    else if backend == "llama" then
      "${if aiDefs.${nickname}.target == "cpu" then "local-cpu" else "local"}/${nickname}"
    else
      "${if aiDefs.${nickname}.target == "cpu" then "local-cpu" else "local"}/${nickname}:latest";

  mainRef = resolveRef (sys.aiMainModel or null);

  # Pi expects the startup model as two settings: `defaultProvider` plus a
  # bare `defaultModel` model id (not the `provider/model` reference).
  # resolveRef yields "provider/model", so split it back into its parts.
  mainParts =
    if mainRef == null then null else lib.splitString "/" mainRef;
  defaultProvider = if mainParts == null then null else lib.head mainParts;
  defaultModelId =
    if mainParts == null then null else lib.concatStringsSep "/" (lib.tail mainParts);

  modelsFile = json.generate "models.json" {
    "$schema" = "https://pi.dev/schemas/models.schema.json";
    inherit providers;
  };

  # Pi's default 16k reserve would make a 32k model compact at 16k, truncating
  # tool results to 2000 chars. Let small windows use most of their context.
  smallContextOverrides = lib.mapAttrs' (
    nickname: model:
    lib.nameValuePair (resolveRef nickname) {
      reserveTokens = 4096;
      keepRecentTokens = 8192;
    }
  ) (lib.filterAttrs (nickname: model: model.num_ctx < 65536 && resolveRef nickname != null) aiDefs);

  # Models with an explicit output cap (e.g. reasoning models) need the
  # compaction reserve to cover maxTokens + a margin so the prompt + full
  # output still fits the context window.
  maxTokensOverrides = lib.mapAttrs' (
    nickname: model:
    lib.nameValuePair (resolveRef nickname) {
      reserveTokens = model.maxTokens + 1024;
    }
  ) (lib.filterAttrs (nickname: model: model.maxTokens != null && resolveRef nickname != null) aiDefs);

  settingsFile = json.generate "settings.json" (
    lib.optionalAttrs (mainRef != null) {
      inherit defaultProvider;
      defaultModel = defaultModelId;
    }
    // {
      compaction = {
        # Summarize more, keep less verbatim: the recent window stays small
        # and everything older is distilled into the structured summary.
        # Raw history is preserved on disk in the session files.
        reserveTokens = 12288;
        keepRecentTokens = 16000;
        modelOverrides = smallContextOverrides // maxTokensOverrides;
      };
    }
  );

  # Pi hard-truncates tool output (50KB/2000 lines) and to 2000 chars during
  # compaction. Tell the model to follow the full-output paths instead of
  # assuming the truncated text is complete.
  appendSystemFile = pkgs.writeText "APPEND_SYSTEM.md" ''
    # Jar's Pi rules

    - If a tool result says it was truncated, do not assume the missing part.
      Read the full output path it provides, or re-run a narrower command
      (`rg`, or `read` with offset/limit).
    - Never invent command output, file contents, or test results. Report only
      what a tool returned.
    - Cite code as file:line.
    - Prefer targeted reads over dumping large files; keep context for the task.
    - No em dashes; use commas, colons, or parentheses.
    - Ask before editing when the task is ambiguous; otherwise make the
      smallest correct change.
  '';
in
{
  config = lib.mkIf (hjm.enable && hjm.harnesses.pi.enable) {
    files = {
      ".pi/agent/models.json".source = modelsFile;
      ".pi/agent/settings.json".source = settingsFile;
      ".pi/agent/APPEND_SYSTEM.md".source = appendSystemFile;
      # read-only gemma scout subagent tool (local-cpu/gem4e2b); auto-discovered
      ".pi/agent/extensions/gemma-scout.ts".source = ./pi/gemma-scout.ts;
      # enforced read-only bash override, loaded only by the scout child
      # (outside the auto-discovered extensions dir on purpose)
      ".pi/agent/readonly-bash.ts".source = ./pi/readonly-bash.ts;
    };
  };
}
