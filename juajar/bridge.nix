# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: NixOS glue between sysset (system) and usrset (hjem user): the ONLY place they meet.
# -=-=-=-=-=-=-=-=-=-=-=
# =-=-=[bridge.nix] =-=-=
# NixOS-only. The liijar modules never read `osConfig` / `sysset` directly, so the
# user layer can also be evaluated off NixOS (a non-NixOS hjem host just fills
# `usrset.system.*` from its own user.nix, or keeps the defaults).
#
#   system -> user : usrset.system.*  facts the user modules need to know
#   user -> system : sysset.*         toggles that live in user.nix but need a system
#                                     half (nvf module, syncthing service, electron
#                                     permit, dconf/flatpak theme names)
#
# Rule: a value has ONE owner. Do not also set a bridged sysset.* option in a host's
# system.nix (it would conflict); set it in user.nix instead.
# =-=-=[end bridge.nix] =-=-=
{ config, lib, ... }:

let
  mainUser = config.sysset.mainUser;
  u = config.hjem.users.${mainUser};
in
{
  config = {
    # [system -> user] facts read by liijar via config.usrset.system.*
    hjem.users.${mainUser}.usrset.system = {
      platform = "nixos";
      hasDesktop = config.sysset.hasDesktop;
      unfree = config.sysset.nix.unfree.enable;
      nixpkgsYoinks = config.sysset.nix.nixpkgsYoinks.enable;
      mullvad = config.sysset.networking.mullvad.enable;
      audioAddon = config.sysset.audio.addon.enable;
      autostart = config.sysset.autostart.commands;
      webapps = config.sysset.webapps; # browser-apps-as-desktop-apps (sysset.webapps)
      # Which inference backend this host runs (shared port).
      aiBackend = if config.sysset.ai.ollama.enable then "ollama" else "llama";
      # Active source tags (ollama: pulled GPU set; llama: all declared sources).
      aiModels =
        if config.sysset.ai.ollama.enable then
          (if config.sysset.ai.enable then config.sysset.ai.ollama.activeModels else [ ])
        else
          lib.unique (lib.mapAttrsToList (_: model: model.source) config.sysset.ai.models);
      aiContextLength = config.sysset.ai.ollama.contextLength;
      # Per-model definitions: nickname -> { alias, source, num_ctx, display, target, moe, ... }.
      aiModelDefs = lib.mapAttrs (name: model: {
        alias = name;
        inherit (model)
          source
          num_ctx
          target
          moe
          nCpuMoe
          hfFile
          maxTokens
          ;
        display = if model.display != null then model.display else name;
      }) config.sysset.ai.models;
      aiSmallModel = config.sysset.ai.smallModel;
      aiMainModel = config.sysset.ai.mainModel;
      aiCpuEnabled =
        if config.sysset.ai.ollama.enable then
          config.sysset.ai.ollama.cpu.enable
        else
          config.sysset.ai.llama.cpu.enable;
      aiCpuPort =
        if config.sysset.ai.ollama.enable then
          config.sysset.ai.ollama.cpu.port
        else
          config.sysset.ai.llama.cpu.port;
      aiPort = config.sysset.ai.port;
    };

    # [user -> system] nvf: sysjar/nvf. syncthing: sysjar/syncthing (runs as mainUser).
    sysset.nvf.enable = u.usrset.editors.nvf.enable;
    sysset.syncthing.enable = u.usrset.syncthing.enable;
    # tablet driver: any declared tablet on the OTD driver turns the system half on
    sysset.opentabletdriver.enable = lib.any (t: t.enable && t.driver == "opentabletdriver") (
      lib.attrValues u.usrset.tablets
    );
    # electron-based editors (vscodium/obsidian) pull an EOL insecure electron;
    # surface it so sysjar/nix can permit it only on the hosts that use one.
    sysset.usesElectronEditor = u.usrset.editors.vscodium.enable || u.usrset.editors.obsidian.enable;
    # theming facts so the system side (dconf/flatpak) names the exact theme.
    sysset.theming = {
      enable = u.usrset.theming.enable;
      accent = u.usrset.theming.accent;
      variant = u.usrset.theming.variant;
      gtkThemeName = u.usrset.theming.gtkThemeName;
      iconThemeName = u.usrset.theming.iconThemeName;
    };
  };
}
