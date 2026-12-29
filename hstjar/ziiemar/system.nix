# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: Host ziiemar: system-level toggle sheet (sysset).
# -=-=-=-=-=-=-=-=-=-=-=
{ pkgs, ... }:

{
  config = {
    system.stateVersion = "25.11"; # [first-install marker: do NOT bump]
    #            [system state version from first install]

    # [host hardware quirk] Drop the OLED panel to 48Hz on battery, 120Hz on AC,
    # to save power. Kept system-level so user.nix stays a pure toggle sheet.
    systemd.user.services.niri-refresh-on-battery = {
      description = "Switch niri eDP-1 refresh rate based on power source";
      after = [ "graphical-session.target" ];
      wantedBy = [ "graphical-session.target" ];
      environment = {
        WAYLAND_DISPLAY = "wayland-1";
      };
      serviceConfig = {
        Type = "simple";
        ExecStart = "${pkgs.writeShellScriptBin "niri-refresh-on-battery" ''
          set -eu
          last=""
          while :; do
            ac=$(cat /sys/class/power_supply/AC/online 2>/dev/null || echo 0)
            if [ "$ac" = "0" ]; then
              mode="2880x1800@48.001"
            else
              mode="2880x1800@120.001"
            fi
            if [ "$mode" != "$last" ]; then
              niri msg output eDP-1 mode "$mode" 2>/dev/null || true
              last="$mode"
            fi
            sleep 10
          done
        ''}/bin/niri-refresh-on-battery";
        Restart = "on-failure";
        RestartSec = 10;
      };
    };

    # Fill this out!
    sysset = {
      # =============[users]
      mainUser = "jar";
      users = [ "jar" ];
      adminUsers = [ "jar" ];
      userDescriptions = {
        jar = "jar";
      };
      # =============[users]^^^

      # =============[base / core packages]
      base = {
        coreTools.enable = true;
        netArchives.enable = true;
        fsTools.enable = true;
        imaging.enable = true;
      };
      # =============[base / core packages]^^^

      # =============[experience install]
      # [pick one or more if you know what you're doing]
      cinnamon.enable = false; # sets cinnamon
      gnome.enable = true; # sets gnome [on by default]
      gdm.enable = true; # sets GDM login manager
      lidm.enable = false; # lidm TUI display manager (not used on this host)
      hyprland.enable = false; # sets hyprland
      niri.enable = false; # sets niri
      mango.enable = true; # sets mango (mangowm)
      cosmic = {
        enable = false; # sets cosmic desktop environment
        greeter = false; # sets cosmic login manager (disables GDM if enabled)
      };
      # =============[experience install]^^^

      # =============[hardware]
      nvidia = {
        enable = false; # NVIDIA GPU drivers and CUDA support
        open = false; # open-source NVIDIA kernel module (Turing/RTX 2000+ only)
      };
      # [kernel] pick one: "default", "latest", "cachyos-latest", "cachyos-bore", "cachyos-lts"
      kernel.variant = "default";
      neverSleep.enable = false; # disable system idle sleep
      automount.enable = true; # auto-mount removable media (udisks2)
      # [TTY console font] bitmap fonts (set null for kernel default):
      #   "ter-116n"    - Terminus 16px (default-size, crisp)
      #   "ter-124n"    - Terminus 24px (medium, good for HiDPI)
      #   "ter-132n"    - Terminus 32px (large, very readable)
      #   "sun12x22"    - Sun Solaris style (classic server look)
      #   "latarcyrheb-sun32" - Large 32px with Cyrillic/Hebrew
      console = {
        font = "ter-132n";
      };
      fonts = {
        enable = true; # master toggle
        minimal = false; # true = terminal font + essentials only
      };
      boot.quiet = false; # silence kernel/udev/systemd startup logs
      boot.fastMenu = false; # set boot loader timeout to 1 second
      boot.grubDevice = null; # systemd-boot host, no GRUB device
      plymouth.enable = true; # custom boot splash logo
      bluetooth.enable = true; # sets blueman in home packages
      # [power management]
      # NOTE: tlp and powerProfiles are mutually exclusive, pick one
      tlp.enable = true;
      tlp.startChargeThreshold = 0;
      tlp.stopChargeThreshold = 80; # no hard cap on HP consumer; BIOS "Adaptive Battery Optimizer" is adaptive
      tlp.cpuEppOnBattery = "power"; # max battery savings (balance_power = default)
      tlp.platformProfileOnBattery = "low-power"; # (cool|quiet|balanced|performance)
      tlp.pcieAspmOnBattery = "powersave"; # deeper PCIe idle states
      powerProfiles.enable = false; # mutually exclusive with tlp
      audio = {
        enable = true; # sets audio and adds some apps
        addon.enable = false; # adds my audio setup
      };
      # =============[hardware]^^^

      # =============[software]
      nix = {
        unfree.enable = true; # allow unfree packages (spotify, chromium, vscodium, steam, ...)
        nh.enable = true; # nh (nix helper) + NH_OS_FLAKE
        nixLd.enable = true; # run unpatched binaries
        storeClean = {
          enable = false; # automatic Nix store GC
          dates = "weekly";
          options = "--delete-older-than 14d";
          persistent = true;
        };
        nixpkgsYoinks.enable = false;
      };
      ai = {
        enable = true; # sets AI tools (llama.cpp, opencode, etc.)
        host = "0.0.0.0"; # bind address for the local backend
        port = 11434;
        llama = {
          enable = true; # local llama.cpp (set false to use opencode/non-local only)
          pinned = false; # stable 26.05 b9190 supports qwen35 and is binary-cached
          gpu = "vulkan"; # llama.cpp backend: vulkan (Intel iGPU) | rocm (AMD) | cuda (NVIDIA) | cpu
          cpu = {
            enable = true; # CPU sidecar for small helper models (gem4e2b)
            port = 11435;
            threads = 6;
          };
        };
        ollama = {
          enable = false; # llama.cpp is the active backend; kept for reference
          gpu = "vulkan";
          contextLength = 32768;
          keepAlive = "30m";
          maxLoadedModels = 1;
          numParallel = 1;
          devices = "";
          flashAttention = true;
          kvCache = "q4_0";
          cpu = {
            enable = false;
            port = 11435;
            modelsDir = "/var/lib/ollama-cpu/models";
            keepAlive = "1h";
            contextLength = 32768;
          };
        };
        models = {
          qwen3p5-9b = {
            source = "hf.co/unsloth/Qwen3.5-9B-GGUF:UD-Q4_K_XL";
            num_ctx = 262144; # SSM hybrid: only 8/32 layers carry KV (~4.4GB q8 at 256k)
            kvCacheK = "q8_0";
            kvCacheV = "q8_0";
            flashAttn = true; # required for quantized V cache
            display = "Qwen3.5 9B";
          };
          gem4e2b = {
            source = "hf.co/unsloth/gemma-4-E2B-it-GGUF:Q4_K_M";
            num_ctx = 32768;
            target = "cpu"; # CPU sidecar helper (opencode small_model / pi scout)
            display = "Gemma 4 E2B";
          };
        };
        mainModel = "qwen3p5-9b";
        smallModel = "gem4e2b";
        webui = {
          enable = false; # Open WebUI chat interface
          port = 8080;
        };
      };
      localsend.enable = true;
      espanso.enable = false; # espanso daemon + Wayland security wrapper
      flatpak.enable = true; # sets flatpak in the system [still needs to be enabled in user.nix]
      gaming = {
        drivers = {
          enable = true; # sets gaming drivers
          amd.enable = false; # sets amd drivers
          intel.enable = true; # sets intel drivers
          nvidia.enable = false; # sets nvidia drivers (Vulkan + 32-bit)
        }; # end of drivers
        codecs.enable = true; # GStreamer + VA-API/Vulkan debug tools
        steam.enable = true; # sets steam and associated libraries for gaming, but not more important drivers
      }; # end of gaming
      virtCam.enable = false; # sets virtual camera for things like OBS
      virt = {
        role = "host"; # libvirtd/QEMU on this host
        gui = true; # virt-manager + gnome-boxes
      }; # end of virt
      portal.enable = true; # XDG portal file pickers
      polkit.enable = true; # polkit authentication agent (gnome polkit)
      security = {
        polkit.enable = true; # run the polkit daemon
        rtkit.enable = true; # realtime CPU priority for audio and games
      };
      systemScripts.enable = true; # jar system helper scripts (nru, updatejar)
      # =============[software]^^^

      # =============[networking]
      networking = {
        networkManager.enable = true;
        ssh.enable = true; # run the OpenSSH daemon
        avahi.enable = true; # mDNS (.local names)
        bbr.enable = true; # TCP BBR congestion control + cake qdisc
        nameservers = [
          "8.8.8.8"
          "1.1.1.1"
        ];
        fleet = {
          enable = true; # pin fleet /etc/hosts + known_hosts
          defaultUser = "jar";
        };
        mullvad.enable = false;
      };
      # =============[networking]^^^

      # =============[Server]
      server = {
        komga.enable = false; # manga/comic server (port 25600)
        jellyfin = {
          enable = false; # sets jellyfin server
          juser = "jar"; # sets jellyfin user for perms for file access
        }; # end of jellyfin
        sleepyjar = {
          enable = false; # sets sleepy service
          interval = "weekly"; # sets interval for sleepy service
          # some* options for sleepy service:
          # daily: reboots every midnight
          # weekly: reboots every Sunday at midnight
          # "Fri 03:00:00": reboots every Friday at 3am
          # "*-*-1,15 02:00:00": reboots on the 1st and 15th of every month at 2am
        }; # end of sleepyjar
        nixdraw = {
          enable = false; # sets up a self-hosted excalidraw Server.
          port = 3000; # sets the port for the excalidraw server
        };
        webjar = {
          enable = true; # ~5mib - self-hosted link page (nginx)
          port = 80;
        };
        outline = {
          enable = false; # sets outline wiki server (local postgres+redis)
          port = 3000; # note: use 3001+ if nixdraw is on (it owns 3000)
          publicUrl = "http://localhost:3000";
          extraConfig = { };
        }; # end of outline
        authentik = {
          enable = false; # sets authentik SSO IdP (login provider for outline)
          port = 9000; # web UI/API port
          adminEmail = "akadmin@ziiemar.local";
          environmentFile = "/var/lib/authentik/env";
          extraConfig = { };
        }; # end of authentik
        cockpit = {
          enable = false; # Cockpit web management UI
          port = 9090;
          openFirewall = false;
          allowUnencrypted = false;
          machines.enable = false; # cockpit-machines (KVM/QEMU)
          podman.enable = false; # cockpit-podman (containers)
          files.enable = false; # cockpit-files (file browser)
          extraOrigins = [ ];
          extraPlugins = [ ];
        }; # end of cockpit
        mysql = {
          enable = false; # local MariaDB/MySQL server
          flavor = "mariadb"; # "mariadb" | "mysql"
          port = 3306;
          bindAddress = "127.0.0.1";
          openFirewall = false;
          dataDir = "/var/lib/mysql";
          databases = [ ];
          users = [ ];
          settings = { };
          initialScript = null;
          workbench = false;
          backup = {
            enable = false;
            databases = [ ];
            location = "/var/backup/mysql";
            calendar = "01:15:00";
          };
        }; # end of mysql
      }; # end of server
    }; # end of sysset

  }; # end of config
}
