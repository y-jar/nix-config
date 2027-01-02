# ╃
#  .▀▀█▀▀ .
#    :▓.:   ar <3
# . ▀▀ : ╃
# -=-=-=-=-=-=-=-=-=-=-=
# goal: Host calender: system-level toggle sheet (sysset).
# -=-=-=-=-=-=-=-=-=-=-=
{ ... }: {
  config = {
    system.stateVersion = "26.05"; # [first-install marker: do NOT bump]
    #            [system state version from first install]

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
        imaging.enable = false;
      };
      # =============[base / core packages]^^^

      # =============[experience install]
      # [pick one or more if you know what you're doing]
      cinnamon.enable = false; # sets cinnamon
      gnome.enable = false; # sets gnome [on by default]
      gdm.enable = true; # sets GDM login manager
      lidm.enable = false; # lidm TUI display manager: parked, auth works but session launch fails (bare `Exec=mango` + no PAM env in child)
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

      # [TTY console font] bitmap fonts (set null for kernel default):
      #   "ter-116n"    - Terminus 16px (default-size, crisp)
      #   "ter-124n"    - Terminus 24px (medium, good for HiDPI)
      #   "ter-132n"    - Terminus 32px (large, very readable)
      #   "sun12x22"    - Sun Solaris style (classic server look)
      #   "latarcyrheb-sun32" - Large 32px with Cyrillic/Hebrew
      console = {
        font = "ter-132n";
      };
      boot.quiet = false; # silence kernel/udev/systemd startup logs
      boot.fastMenu = false; # set boot loader timeout to 1 second
      plymouth.enable = false; # custom boot splash logo

      bluetooth.enable = false; # sets blueman in home packages
      neverSleep.enable = false; # disable system idle sleep
      automount.enable = true; # auto-mount removable media (udisks2)
      # [power management]
      tlp.enable = false; # NOTE: mutually exclusive with powerProfiles, pick one
      tlp.startChargeThreshold = 0;
      tlp.stopChargeThreshold = 100;
      tlp.cpuEppOnBattery = "balance_power"; # (default|performance|balance_performance|balance_power|power)
      tlp.platformProfileOnBattery = "balanced"; # (cool|quiet|balanced|performance)
      tlp.pcieAspmOnBattery = "default"; # (default|performance|powersave|powersupersave)
      powerProfiles.enable = true;
      audio = {
        enable = true; # sets audio and adds some apps
        addon.enable = true; # adds my audio setup
      };
      # =============[hardware]^^^

      # =============[software]
      nix.unfree.enable = true; # allow unfree packages (spotify, chromium, vscodium, steam, ...)
      nix.nixpkgsYoinks.enable = true;
      ai = {
        enable = true; # sets AI tools (opencode, llama.cpp, ollama)
        llama = {
          enable = true; # llama.cpp router backend (Qwen4 n-cpu-moe)
          pinned = true; # master rev from stupidSuperUnstable.toml (nix run .#update llama)
          gpu = "rocm";
          cpu.enable = true; # gemma helper on 11435 (no VRAM, no eviction of the master)
        };
        ollama = {
          enable = false; # migrated to llama.cpp; kept for reference
          gpu = "rocm";
          contextLength = 32768;
          keepAlive = "30m";
          maxLoadedModels = 1;
          numParallel = 1;
          flashAttention = true;
          kvCache = "q4_0";
          devices = "GPU-6a91c53ed47a63c3"; # exclude Granite Ridge iGPU
        };

        models = {
          qwen3-coder = {
            source = "hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:UD-Q4_K_XL";
            num_ctx = 51200; # q8 KV ~2.6GB; frees VRAM for expert layers
            moe = true; # experts in RAM, attention/KV on GPU
            nCpuMoe = 28; # fit-tested at 50k: ~13GB VRAM, ~26 t/s
            kvCacheK = "q8_0";
            kvCacheV = "q8_0";
            flashAttn = true; # required for quantized V cache
          };
          qwen3p8-27b = {
            source = "hf.co/unsloth/Qwen3.8-27B-GGUF:UD-Q4_K_XL";
            num_ctx = 32768; # dense: q8 KV ~4.5GB all layers, so it spills
            ngl = 36; # fit-tested at 32k: ~13.4GB VRAM, ~3.6 t/s
            kvCacheK = "q8_0";
            kvCacheV = "q8_0";
            flashAttn = true;
          };
          qwen3p5-9b = {
            source = "hf.co/unsloth/Qwen3.5-9B-GGUF:UD-Q4_K_XL";
            num_ctx = 262144; # SSM hybrid: only 8/32 layers carry KV (~4.4GB q8 at 256k)
            ngl = 32; # all layers + KV on GPU; no silent fit spill
            kvCacheK = "q8_0";
            kvCacheV = "q8_0";
            flashAttn = true;
          };
          qwen4-35b = {
            source = "hf.co/unsloth/Qwen4-35B-A3B-GGUF:UD-Q4_K_M";
            num_ctx = 262144; # q4 KV ~6.2GB; more expert layers move to RAM
            moe = true; # experts in RAM, attention/KV on GPU
            nCpuMoe = 33; # fit-test target for 256k: ~14GB VRAM, ~8 GPU expert layers
            kvCacheK = "q4_0";
            kvCacheV = "q4_0";
            flashAttn = true; # required for quantized V cache
            overrideTensor = "per_layer_token_embd=CPU"; # Qwen4 PLE n-gram table stays in RAM
            specType = "draft-mtp"; # Qwen4 MTP heads (in the GGUF) for speculative decode
            specDraftNMax = 3;
            maxTokens = 49152; # Pi/opencode output cap: 20k thinking + ~28k answer
            reasoningEffort = "high"; # deep thinking (Qwen4 default), not low-effort
            reasoningBudget = 20480; # ~20k thinking cap per turn; forces end-of-think if looping
            reasoningBudgetMessage = "Thinking budget reached for this turn. Finish this line of thought now, then act: call your next tool or give your final answer. You can think again on the next turn.";
            reasoningPreserve = true; # keep earlier reasoning traces in history (multi-turn continuity)
          };
          inkling2-mini = {
            source = "hf.co/unsloth/Inkling-2-Mini-GGUF:UD-Q4_K_XL";
            num_ctx = 262144; # max that fits: q4 KV ~2.4GB + ~7.9GB compute + 1.3GB model on GPU
            moe = true; # 24 layers (middle 12 loop 3x); experts in RAM
            nCpuMoe = 24; # all expert layers in RAM: ~15.5GB host buffer, ~15 t/s, ~2.3GB headroom
            kvCacheK = "q4_0";
            kvCacheV = "q4_0";
            flashAttn = true; # required for quantized V cache
            batchSize = 128; # looped 48-layer graph: keep the compute PP buffer ~7.9GB
            ubatchSize = 64;
            loadMode = "none"; # tensor overrides + mmap is slower (llama.cpp warning)
          };
          nemochonk-95b = {
            source = "hf.co/unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF:UD-Q4_K_XL";
            num_ctx = 1048576; # 1M train ctx: sparse attention q4 KV ~2.4GB + indexer fits in remaining VRAM
            moe = true; # 29 MoE layers among 72 sublayers; experts in RAM
            nCpuMoe = 41; # all MoE layers in RAM (max index 40); GPU experts gave no gain, ~11.4GB VRAM
            kvCacheK = "q4_0";
            kvCacheV = "q4_0";
            flashAttn = true;
            loadMode = "none"; # tensor overrides + mmap was ~15% slower; ~46GiB pinned in RAM
            specType = "draft-mtp"; # 3-token MTP head; llama.cpp auto-downloads the repo's mtp- Q8_0 sidecar
            specDraftNMax = 3;
            maxTokens = 49152; # Pi/opencode output cap: 20k thinking + ~28k answer
            reasoningEffort = "high"; # Mistral default (low/high/max available)
            reasoningBudget = 20480; # backstop against reasoning loops
            reasoningBudgetMessage = "Thinking budget reached for this turn. Finish this line of thought now, then act: call your next tool or give your final answer. You can think again on the next turn.";
            reasoningPreserve = true; # keep earlier reasoning traces in history
          };
          gem4e2b = {
            source = "hf.co/unsloth/gemma-4-E2B-it-GGUF:Q4_K_M";
            num_ctx = 32768;
            target = "cpu"; # llama ngl=0
          };
        };
        mainModel = "qwen3p5-9b"; # fast, fully-GPU primary; coder/27B are optional
        smallModel = "gem4e2b"; # CPU sidecar helper (opencode small_model/explore)

        host = "127.0.0.1"; # keep local backend private to this machine
        port = 11434;
        webui = {
          enable = false; # Open WebUI chat interface
          port = 8080;
        };
      };
      localsend.enable = true;
      # syncthing: toggled in user.nix (usrset.syncthing), bridged here by hjemkey
      espanso.enable = true; # espanso daemon + Wayland security wrapper
      flatpak.enable = false; # sets flatpak in the system [still needs to be enabled in user.nix]
      gaming = {
        drivers = {
          enable = true; # sets gaming drivers
          amd.enable = true; # sets amd drivers
          intel.enable = false; # sets intel drivers
          nvidia.enable = false; # sets nvidia drivers [NOT IMPLEMENTED]
        }; # end of drivers
        steam.enable = true; # sets steam and associated libraries for gaming, but not more important drivers
      }; # end of gaming
      virtCam.enable = true; # sets virtual camera for things like OBS
      virt = {
        role = "host"; # libvirtd/QEMU on this host
        gui = true; # virt-manager + gnome-boxes
      }; # end of virt
      portal.enable = true; # XDG portal file pickers
      polkit.enable = true; # polkit authentication agent (gnome polkit)
      networking.mullvad.enable = true; # mullvad vpn ~43Mib
      # =============[software]^^^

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
          # =-=-=-=Usage:
          # LOCAL: http://localhost:3000
          # REMOTE: http://PH_Hostname:3000 or http://PH_IP_address:3000
        }; # end of nixdraw
        webjar = {
          enable = true; # self-hosted link page (nginx)
          port = 80;
        };
        outline = {
          enable = false; # sets outline wiki server (local postgres+redis)
          port = 3000; # note: use 3001+ if nixdraw is on (it owns 3000)
        }; # end of outline
        authentik = {
          enable = false; # sets authentik SSO IdP (login provider for outline)
          port = 9000; # web UI/API port
        }; # end of authentik
        mysql = {
          enable = true;
          flavor = "mysql"; # Oracle MySQL 8.x (pkgs.mysql84); switch to "mariadb" anytime
          databases = [ "bank" ]; # CIT 244 banking project
          users = [
            {
              name = "jar"; # unix-socket auth (no password) for the local Python app
              ensurePermissions = {
                "bank.*" = "ALL PRIVILEGES";
              };
            }
          ];
          workbench = true; # mysql-workbench GUI (docs/screenshots)
          backup = {
            enable = true;
            databases = [ "bank" ];
          }; # end of backup
        }; # end of mysql
      }; # end of server
      # =============[Server]^^^
    }; # end of sysset
  }; # end of config
}
