# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: Host petrichor: user toggle sheet (usrset).
# (kwaytea's Pewta)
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
    name = "kway"; # [CHANGE THIS] for git
    email = "kwayckyle@gmail.com"; # [CHANGE THIS] for git

    # core [users, shell, basic things]
    zsh.enable = true;
    wine.enable = true; # ~500mib - windows compatibility layer (opt-in)

    # =========[experience]
    hyprland.enable = hyprlandEnable;
    niri = {
      enable = niriEnable;
      shelljar.enable = true; # my quickshell island shell
      noctalia.enable = false; # noctalia desktop shell
    };
    mango = {
      enable = mangoEnable;
      shelljar.enable = true; # my quickshell island shell
    };
    fuzzel.enable = true; # ~10mib - sets launcher fuzzel
    jarul = {
      enable = false; # main launcher (takes Mod+D from shelljar)
      variant = "source"; # source (compiled) | binary (prebuilt, x86_64 only)
    };
    jarwalls = {
      enable = false; # wallhaven.cc browser
      variant = "source"; # source (compiled) | binary (prebuilt, x86_64 only)
    };
    theming = {
      enable = true;
      variant = "dark";
      accent = "orange";
      blackness = true;
      cursorSize = 36;
    };
    resYoink = {
      enable = true; # symlinks resources into ~/resjar/ [~300+mib for wallpapers]
      wallpapers.enable = true;
      icons.enable = true;
      profilePictures.enable = false;
      minecraftSkins.enable = false;
    };
    # =========[experience]^^^

    # =========[appstream]
    browsers = {
      enable = true; # ~500mib - librewolf + firefox
      firefox.enable = true; # firefox [work]
      librewolf.enable = false; # librewolf [personal]
      chromium.enable = false; # enables chromium [personal]
      default = "firefox"; # preferred browser: WM Super+B/Mod+B + default mime browser
    };
    terminal = {
      enable = true; # ~30mib - sets terminal as foot + kitty + alacritty
      font = "monocraft"; # options: "IntoneMono Nerd Font" "Monocraft" "Miracode"
      fontSize = 16; # font size (default: 14)
    };
    syncthing.enable = false; # file sync (web UI at localhost:8384)
    editors = {
      enable = true; # ~600mib - VSCodium + Zed + Obsidian + Helix + NVF
      vscodium.enable = true; # ~300mib
      zed.enable = false; # ~200mib
      obsidian.enable = false; # ~200mib
      nvf.enable = true; # ~200mib - neovim config
      helix.enable = false; # ~20mib
      cherrytree.enable = false; # ~150mib - hierarchical note-taking
      pycharm.enable = false; # ~2.5gib - PyCharm Professional (unfree)
    }; # end of editors
    chatApps = {
      enable = true;
      discord.enable = true; # ~300mib
      halloy.enable = false; # ~69mib nice
    };
    espanso = import ../../juajar/data/espansoconf.nix { enable = false; }; # ~30mib - espanso text expander
    flatpak.enable = true; # ~10mib - flatpak + bazaar
    # [file explorers]
    nautilus.enable = true; # ~50mib
    yazi.enable = true; # ~10mib
    ranger.enable = false; # ~20mib
    # [media]
    media = {
      enable = true; # media master toggle
      mpv.enable = true; # mpv video player + yt-dlp
      downloaders.enable = false; # ffmpeg + yt-dlp
      musicApps.enable = true; # quodlibet, gapless, blanket
      audioEditor.enable = false; # audacity
      viewers.enable = true; # constrict, anki
      defaultApps.enable = true; # default mime apps + loupe/showtime/file-roller
    };
    keepass.enable = true; # ~100mib
    gaming = {
      prism.enable = true; # ~200mib - Prism Launcher [minecraft]
      heroic.enable = true; # ~300mib - Heroic [gog, epic.. other]
    }; # end of gaming
    # =========[appstream]^^^

    # =========[creative tools]
    creation = {
      enable = true; # creation master toggle
      imageTools.enable = true; # krita, gimp, inkscape, ...
      obs.enable = true; # ~400mib - OBS Studio + plugins
      kdenlive.enable = false; # sets kdenlive
      threeD.enable = false; # blender, blockbench
      astronomy.enable = true; # stellarium, celestia
    };
    office.enable = true; # ~800mib - LibreOffice + Pandoc
    # =========[creative tools]^^^

    # =========[management]
    inputMethods.japanese.enable = false; # ~100mib - fcitx5 + Mozc
    inputMethods.korean.enable = false; # ~100mib - fcitx5 + Hangul
    ai = {
      enable = aiEnable; # sets AI tools like opencode, llama.cpp
      harnesses.opencode.enable = true; # opencode CLI + GUI
      lmstudio.enable = false; # LM Studio (~2.3GiB) set false to save space
    };
    dictation.enable = false; # voxtype push-to-talk dictation + meeting/VTT transcript (F9)
    git.enable = true; # ~10mib - git + gh + lazygit
    tuneshon.enable = false; # NixOS update tool (gui + cli)
    nueon.enable = true; # conlang editor/creation app
    nueon.binary = true; # use the prebuilt release .deb
    bluetooth.enable = false; # ~5mib - blueman
    dev = {
      enable = false; # dev master toggle
      dotnet.enable = true; # dotnet SDK
      node.enable = true; # nodejs
      cc.enable = true; # gcc
      go.enable = true; # go
      nixTools.enable = true; # nix language servers + formatters
      sqlTools.enable = false; # dbeaver
    };
    fastfetch.enable = true; # sets fastfetch
    # =========[management]^^^
  }; # end of usrset
}
