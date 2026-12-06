# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: jai manifest (~/.config/jai/models.json) from the bridge facts.
# -=-=-=-=-=-=-=-=-=-=-=
# The `jai` binary (stdlib Go) reads this to list/pull/run/inspect models and
# live-monitor the active backend.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  hjm = config.usrset.ai;
  sys = config.usrset.system;
  defs = sys.aiModelDefs or { };

  manifest = pkgs.writeText "jai-models.json" (
    builtins.toJSON {
      backend = sys.aiBackend or "ollama";
      port = sys.aiPort or 11434;
      cpuPort = sys.aiCpuPort or 11435;
      models = lib.mapAttrsToList (name: model: {
        nickname = name;
        inherit (model)
          source
          num_ctx
          target
          moe
          display
          ;
      }) defs;
    }
  );
in
{
  config = lib.mkIf hjm.enable {
    files.".config/jai/models.json".source = manifest;
  };
}
