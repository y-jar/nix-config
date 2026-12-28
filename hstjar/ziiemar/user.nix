# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: Host ziiemar: user toggle sheet (usrset).
# -=-=-=-=-=-=-=-=-=-=-=
{
  hyprlandEnable,
  niriEnable,
  mangoEnable,
  aiEnable,
  ...
}:

{
  usrset = {
    name = "y-jar"; # [CHANGE THIS] for git
    email = "park.7qs@gmail.com"; # [CHANGE THIS] for git

    # core [users, shell, basic things]
    zsh.enable = true;
    wine.enable = true; # ~500mib - windows compatibility layer (opt-in)
    cowsay.enable = true; # cowsay + fortune pipes
    packages.install = true; # install module packages
    scripts.enable = true; # shared helper scripts

    # =========[experience]
    hyprland = {
      enable = hyprlandEnable;
      shelljar.enable = false; # my quickshell island shell
      noctalia.enable = false; # noctalia desktop shell
    };
    niri = {
      enable = niriEnable;
      shelljar.enable = false; # my quickshell island shell
      # 26.11: pkgs.noctalia-shell removed from nixpkgs (unmaintained).
      # WM modules are migrated to noctalia v5 (binary `noctalia`, IPC
      # `noctalia msg <cmd>`); parked here until the v5 session is verified
      # on real hardware. Flip to true once confirmed.
      noctalia.enable = false;
    };
    mango = {
      enable = mangoEnable;
      shelljar.enable = false; # my quickshell island shell
      noctalia.enable = false; # noctalia desktop shell
    };
    fuzzel.enable = true; # sets launcher fuzzel
    jarul = {
      enable = false; # main launcher (takes Mod+D from shelljar)
      variant = "source"; # source (compiled) | binary (prebuilt, x86_64 only)
    };
    jarwalls = {
      enable = false; # wallhaven.cc browser
      variant = "source"; # source (compiled) | binary (prebuilt, x86_64 only)
    };
    tablets.xppen = {
      enable = false; # no pen display on this host
      driver = "opentabletdriver";
    };
    theming = {
      enable = true;
      variant = "dark";
      accent = "orange";
      blackness = true;
      cursorSize = 36;
    };
    resYoink = {
      enable = true;
      wallpapers.enable = true;
      icons.enable = true;
      profilePictures.enable = true;
      minecraftSkins.enable = false;
      krita.enable = true;
    };
    # =========[experience]^^^

    # =========[appstream]
    browsers = {
      enable = true; # sets firefox and librewolf [work and personal]
      firefox.enable = true; # firefox [work]
      librewolf.enable = false; # librewolf [personal]
      chromium.enable = true; # enables chromium [personal]
      default = "firefox"; # preferred browser: WM Super+B + default mime browser
    };
    terminal = {
      enable = true;
      font = "IntoneMono Nerd Font"; # options: "IntoneMono Nerd Font" "Monocraft" "Miracode"
      fontSize = 14; # font size (default: 14)
    };
    syncthing.enable = false; # file sync (web UI at localhost:8384)
    editors = {
      enable = true; # sets all editors
      vscodium.enable = true; # sets vscodium
      zed.enable = true; # sets zed
      obsidian.enable = true; # sets obsidian
      nvf.enable = true; # sets nvf config for neovim [~2G]
      helix.enable = true; # sets helix
      cherrytree.enable = false; # sets cherrytree
      pycharm.enable = false; # sets pycharm
    }; # end of editors
    chatApps = {
      enable = false;
      discord.enable = true;
      halloy.enable = false;
    };
    mullvad = {
      bypassEnable = false; # VPN bypass shims disabled
      bypass = [ ];
    };
    espanso = import ../../juajar/data/espansoconf.nix { enable = false; }; # espanso text expander
    flatpak.enable = false; # sets flatpak and adds bazaar
    # [file explorers]
    nautilus.enable = true; # sets nautilus
    yazi.enable = true; # sets yazi
    ranger.enable = false; # sets ranger
    # [media]
    media = {
      enable = true; # media master toggle
      mpv.enable = true; # mpv video player + yt-dlp
      downloaders.enable = true; # ffmpeg + yt-dlp
      musicApps.enable = false; # quodlibet, gapless, blanket
      audioEditor.enable = false; # audacity
      viewers.enable = true; # constrict, anki
      defaultApps.enable = true; # default mime apps + loupe/showtime/file-roller
    };
    keepass.enable = true; # sets keepassxc
    gaming = {
      prism.enable = false; # sets prismlauncher [minecraft]
      heroic.enable = false; # sets heroic [gog, epic.. other]
      protonplus.enable = false; # proton-ge/luxtorpeda compat tools manager
    }; # end of gaming
    # =========[appstream]^^^

    # =========[creative tools]
    creation = {
      enable = false; # creation master toggle
      imageTools.enable = false; # krita, gimp, inkscape, ...
      kritaXWayland.enable = false; # KDE 524685 workaround (krita disabled)
      obs.enable = false; # sets up obs studio
      kdenlive.enable = false; # sets kdenlive
      threeD.enable = false; # blender, blockbench
      astronomy.enable = false; # stellarium, celestia
    };
    office.enable = true; # sets libreoffice and other apps
    # =========[creative tools]^^^

    # =========[management]
    inputMethods.japanese.enable = true; # sets japanese input
    inputMethods.korean.enable = false; # sets korean input
    ai = {
      enable = aiEnable; # sets AI tools like opencode, llama.cpp
      harnesses = {
        opencode.enable = true; # opencode CLI + GUI
        pi.enable = true; # Pi coding agent (models.json generated)
        herdr = {
          enable = true; # Herdr TUI agent workspace
          desktop = true; # Herdr desktop app + herdr-core
        };
      };
      lmstudio.enable = false; # LM Studio (~2.3GiB) set false to save space
    };
    dictation.enable = false; # voxtype push-to-talk dictation + meeting/VTT transcript (F9)
    git.enable = true; # sets git
    tuneshon = {
      enable = false; # NixOS update tool (gui + cli)
      configDir = "/etc/nixos";
      bootLoader = "systemd-boot";
      logFile = "/home/jar/.config/tuneshon/tuneshon.log";
      overwrite = false;
    };
    nueon.enable = true; # conlang editor/creation app
    nueon.binary = true; # use the prebuilt release .deb
    bluetooth.enable = true; # sets blueman in home packages
    dev = {
      enable = false; # dev master toggle
      python.enable = false; # python (pyenv + pip)
      dotnet.enable = false; # dotnet SDK
      node.enable = false; # nodejs
      cc.enable = false; # gcc
      go.enable = false; # go
      nixTools.enable = false; # nix language servers + formatters
      sqlTools.enable = false; # dbeaver
    };
    fastfetch.enable = true; # sets fastfetch
    # =========[management]^^^
  }; # end of usrset
}
