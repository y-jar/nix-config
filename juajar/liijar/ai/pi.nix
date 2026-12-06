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

  json = pkgs.formats.json { };

  modelEntry = idOf: _nickname: model: {
    id = idOf _nickname;
    name = model.display;
    contextWindow = model.num_ctx;
  };

  llamaModels = lib.mapAttrsToList (modelEntry (n: n)) aiDefs;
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
          models = llamaModels;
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
      "local/${nickname}"
    else
      "${if aiDefs.${nickname}.target == "cpu" then "local-cpu" else "local"}/${nickname}:latest";

  mainRef = resolveRef (sys.aiMainModel or null);

  modelsFile = json.generate "models.json" {
    "$schema" = "https://pi.dev/schemas/models.schema.json";
    inherit providers;
  };

  settingsFile = json.generate "settings.json" (
    lib.optionalAttrs (mainRef != null) { defaultModel = mainRef; }
  );
in
{
  config = lib.mkIf (hjm.enable && hjm.harnesses.pi.enable) {
    files = {
      ".pi/agent/models.json".source = modelsFile;
      ".pi/agent/settings.json".source = settingsFile;
    };
  };
}
