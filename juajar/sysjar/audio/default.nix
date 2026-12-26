# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: PipeWire audio stack + tools (system-level enable).
# -=-=-=-=-=-=-=-=-=-=-=
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.sysset.audio; # shortens config.sysset.audio
in
{
  imports = [ ./addon.nix ];
  options = {
    sysset.audio = {
      enable = lib.mkEnableOption "Enable audio (~100MiB, PipeWire + tools)";
    }; # end of sysset.audio
  }; # end of options

  # config to enable audio
  config = lib.mkIf cfg.enable {
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true; # <-- I need this for some games
      pulse.enable = true; # enables PulseAudio translation
      # 26.11: pipewire.jack.enable is deprecated (global LD_LIBRARY_PATH
      # impurity). If a JACK app is ever needed, wrap just that package
      # with pkgs.pipewire.jack (pw-jack) instead of enabling globally.
    }; # end of services.pipewire

    # hardware 32-bit audio support is enabled globally
    services.pulseaudio = {
      enable = false;
      support32Bit = true;
    }; # end of services.pulseaudio

    environment.systemPackages = [
      pkgs.pulseaudioFull # full pulseaudio libs for compatibility
      pkgs.easyeffects # audio mixer
      pkgs.qpwgraph # Qt graph manager for PipeWire, similar to QjackCtls
      pkgs.pavucontrol # PulseAudio Volume Control
    ]; # end of environment.systemPackages
  }; # end of config
}
