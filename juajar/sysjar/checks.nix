# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: Cross-module sanity assertions (no options, no config besides assertions).
# -=-=-=-=-=-=-=-=-=-=-=
# A check that only concerns ONE module lives in that module. Checks that compare
# two or more modules (so neither owns them) live here: desktop exclusivity, port
# clashes between services, a service that needs another one.
{ config, lib, ... }:
let
  s = config.sysset;

  # [desktop environments] one DE per host (compositors like niri/mango/hyprland
  # may sit next to one DE, they are not DEs)
  desktops = lib.filterAttrs (_: enabled: enabled) {
    gnome = s.gnome.enable;
    cosmic = s.cosmic.enable;
    cinnamon = s.cinnamon.enable;
  };

  # [service ports] every enabled service that binds a fixed port on the host
  services = [
    {
      name = "komga";
      enable = s.server.komga.enable;
      port = 25600;
    }
    {
      name = "jellyfin";
      enable = s.server.jellyfin.enable;
      port = 8096;
    }
    {
      name = "nixdraw";
      enable = s.server.nixdraw.enable;
      port = s.server.nixdraw.port;
    }
    {
      name = "outline";
      enable = s.server.outline.enable;
      port = s.server.outline.port;
    }
    {
      name = "authentik";
      enable = s.server.authentik.enable;
      port = s.server.authentik.port;
    }
    {
      name = "webjar";
      enable = s.server.webjar.enable;
      port = s.server.webjar.port;
    }
    {
      name = "cockpit";
      enable = s.server.cockpit.enable;
      port = s.server.cockpit.port;
    }
    {
      name = "ai (llama.cpp)";
      enable = s.ai.enable && s.ai.llama.enable;
      port = s.ai.port;
    }
    {
      name = "ai (ollama)";
      enable = s.ai.enable && s.ai.ollama.enable;
      port = s.ai.port;
    }
    {
      name = "ai (ollama-cpu)";
      enable = s.ai.enable && s.ai.ollama.enable && s.ai.ollama.cpu.enable;
      port = s.ai.ollama.cpu.port;
    }
    {
      name = "ai (open webui)";
      enable = s.ai.enable && s.ai.webui.enable;
      port = s.ai.webui.port;
    }
  ];
  active = lib.filter (x: x.enable) services;
  clashes = lib.filterAttrs (_: names: lib.length names > 1) (
    lib.groupBy' (acc: x: acc ++ [ x.name ]) [ ] (x: toString x.port) active
  );

  # [ai models] aliases, nicknames, and the measured VRAM budget.
  ai = s.ai;
  validModelRef =
    m:
    builtins.match "hf\\.co/[^/]+/[^:]+(:.+)?$" m != null
    || builtins.match "[a-zA-Z0-9._-]+(:[a-zA-Z0-9._-]+)?" m != null;
  validNickname = n: builtins.match "[a-z0-9][a-z0-9._-]*" n != null;
  modelNames = lib.attrNames ai.models;
  displayNames = lib.mapAttrsToList (n: m: if m.display != null then m.display else n) ai.models;
  modelSourceList = lib.mapAttrsToList (_: m: m.source) ai.models;
  badRefs = builtins.filter (m: !(validModelRef m)) modelSourceList;
  badNames = builtins.filter (n: !(validNickname n)) modelNames;
  sourceCollisions = builtins.filter (n: builtins.elem n modelSourceList) modelNames;
  cpuModels = lib.filterAttrs (_: m: m.target == "cpu") ai.models;
  badLlamaSources = builtins.filter (m: builtins.match "hf\\.co/.+" m == null) modelSourceList;
  resolves =
    ref:
    ref == null
    || builtins.hasAttr ref ai.models
    || builtins.any (m: m.source == ref) (lib.attrValues ai.models);
in
{
  assertions = [
    {
      assertion = lib.length (lib.attrNames desktops) <= 1;
      message = "only one desktop environment per host, but these are enabled: ${toString (lib.attrNames desktops)}";
    }
    {
      assertion = clashes == { };
      message = "two services want the same port: ${
        lib.concatStringsSep "; " (lib.mapAttrsToList (port: names: "${port} <- ${toString names}") clashes)
      }";
    }
    {
      assertion = !(s.ai.enable && s.ai.webui.enable) || (s.ai.llama.enable || s.ai.ollama.enable);
      message = "sysset.ai.webui needs a local AI backend: set sysset.ai.llama.enable or sysset.ai.ollama.enable = true.";
    }
    {
      assertion = !(s.ai.llama.enable && s.ai.ollama.enable);
      message = "sysset.ai: enable only one of llama or ollama at a time.";
    }
    {
      assertion =
        let
          u = config.hjem.users.${config.sysset.mainUser}.usrset.gaming;
        in
        !(u.protonplus.enable && !s.gaming.steam.enable && !u.heroic.enable);
      message = "usrset.gaming.protonplus needs a managed launcher: enable sysset.gaming.steam (system.nix) or usrset.gaming.heroic (user.nix).";
    }
    {
      assertion =
        !(s.ai.enable && s.ai.ollama.enable && s.ai.ollama.kvCache != "f16") || s.ai.ollama.flashAttention;
      message = "sysset.ai.ollama.kvCache (${s.ai.ollama.kvCache}) requires flashAttention = true.";
    }
  ]
  ++ lib.optionals s.ai.enable [
    {
      assertion = ai.models != { };
      message = "sysset.ai.models is empty.";
    }
    {
      assertion = badRefs == [ ];
      message = "Invalid model source(s): ${lib.concatStringsSep ", " badRefs}. Use hf.co/org/repo:QUANT or name:tag.";
    }
    {
      assertion = badNames == [ ];
      message = "Invalid models nickname(s): ${lib.concatStringsSep ", " badNames}. Use [a-z0-9][a-z0-9._-]*.";
    }
    {
      assertion = sourceCollisions == [ ];
      message = "models nickname collides with a source tag: ${lib.concatStringsSep ", " sourceCollisions}.";
    }
    {
      assertion = lib.length displayNames == lib.length (lib.unique displayNames);
      message = "Duplicate models display names: ${lib.concatStringsSep ", " displayNames}.";
    }
    {
      assertion =
        lib.length (lib.attrNames cpuModels) == 0
        || (if s.ai.llama.enable then s.ai.llama.cpu.enable else s.ai.ollama.cpu.enable);
      message = "cpu-target models require the active backend's CPU sidecar: sysset.ai.llama.cpu.enable or sysset.ai.ollama.cpu.enable.";
    }
    {
      assertion = lib.all (
        m: m.kvCacheV == null || m.kvCacheV == "f16" || m.flashAttn == true
      ) (lib.attrValues ai.models);
      message = "models with kvCacheV != f16 require flashAttn = true.";
    }
    {
      assertion = !s.ai.llama.enable || badLlamaSources == [ ];
      message = "llama.cpp requires hf.co/<org>/<repo>:<QUANT> sources; got: ${lib.concatStringsSep ", " badLlamaSources}.";
    }
    {
      assertion = resolves ai.smallModel;
      message = "sysset.ai.smallModel is not a nickname or known source.";
    }
    {
      assertion = resolves ai.mainModel;
      message = "sysset.ai.mainModel is not a nickname or known source.";
    }
    {
      assertion = ai.smallModel == null || ai.mainModel == null || ai.smallModel != ai.mainModel;
      message = "sysset.ai.smallModel and mainModel must differ.";
    }
  ];
}
