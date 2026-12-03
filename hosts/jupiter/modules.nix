{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  ...
}: {
  imports = [../../modules];

  config = {
    security.sudo.extraRules = [
      {
        users = ["tiebe"];
        commands = [
          {
            command = "ALL";
            options = ["NOPASSWD"];
          }
        ];
      }
    ];

    tiebe = {
      base = {
        age.enable = true;
        locale.enable = true;
        nix.enable = true;
      };

      system = {
        boot = {
          darlings.enable = true;
          # evictDarlings.enable = true;
          systemd-boot.enable = true;
          secureBoot.enable = true;
          eac.internal = {
            enable = true;
            autoUpdate = true;
            espUUID = "020D-1E55";
          };
        };

        networking = {
          network.enable = true;
          wifi.enable = true;
          bluetooth.enable = true;
          tailscale.enable = true;
        };

        users.tiebe = {
          enable = true;
          email.enable = true;
        };

        users.robbin.enable = true;

        sound.enable = true;
        #sound.deepFilter.enable = true;
        sound.arctisEq.enable = true;
        ddc.enable = true;
      };

      theme.catppuccin.enable = true;

      desktop = {
        # plasma.enable = true;

        hyprland = {
          enable = true;

          # Lock screen and idle handling come from DankMaterialShell.
          idle.enable = false;
          lock.enable = false;

          animations.enable = true;
          binds.enable = true;
          binds.monitorBrightness.enable = true;
          windowrules.enable = true;

          # Auto-selects the running game when an app asks the portal to
          # screencast; falls back to the normal picker when no game is up.
          sharePicker.enable = true;

          greetd.enable = true;
          keyring.enable = true;

          programs = {
            dankMaterialShell.enable = true;

            # Replaced by DankMaterialShell.
            quickshell.enable = false;
            waybar.enable = false;
            swaync.enable = false;
            wlogout.enable = false;
          };
        };

        apps = {
          bambu-studio.enable = true;
          orcaslicer.enable = true;
          open-bamboo-networking.enable = true;
          fusion360.enable = true;
          opencode.enable = false;
          claude-code.enable = true;
          codex.enable = true;
          forgecode.enable = false;
          discord.enable = true;
          discord.vencord = false;
          steam.enable = true;
          heroic.enable = true;
          vencord.enable = true;
          wezterm.enable = true;
          vscode.enable = true;
          firefox.enable = true;
          media.enable = true;
          music-assistant.enable = true;
          parsec.enable = false;
          office.enable = true;
          minecraft.enable = true;
          thunderbird.enable = true;
          obsidian.enable = true;
          httptoolkit.enable = true;
          localsend.enable = true;
          intellij.enable = true;
          k3b.enable = true;
          picard.enable = true;
          # DankMaterialShell's spotlight launcher replaces rofi.
          rofi.enable = false;
          quantframe.enable = false;
          omp.enable = true;
          remanager.enable = true;
          wfinfo-ng.enable = true;
          frameforge.enable = false;
        };
      };

      terminal = {
        zsh.enable = true;
        utils = {
          basic.enable = true;
          advanced.enable = true;
          reverse-engineering.enable = true;

          # neovim.enable = true;
          fastfetch.enable = true;
          helix.enable = true;
        };
      };

      services = {
        winapps.enable = true;
        #docker.enable = true;
        podman.enable = true;
        # CUPS; also supplies cups-pk-helper, which DMS's printer widget needs.
        printing.enable = true;
        ssh-server.enable = true;
        # sunshine.enable = true;
        # vr.enable = true;
        gpg.enable = true;
        #lorri.enable = true;
        #cachix.enable = true;
        #openvpn.enable = true;
        nextcloud.enable = true;
        devenv.enable = true;
        #variety.enable = true;
        bitfocus-companion.enable = true;
        ratbagd.enable = true;
        nova-chatmix.enable = true;
        boinc.enable = false;
        windows = {
          enable = false;
          uuid = "03560274-043c-0572-b206-1e0700080009";

          cpu = {
            cores = 9;
            threads = 2;
          };

          memory = 29;
          diskPath = "/persist/windows/windows.qcow2";
          nvramPath = "/persist/windows/nvram.fd";

          sysinfo = {
            bios = {
              vendor = "American Megatrends International, LLC.";
              version = "FK";
              date = "09/27/2024";
            };

            system = {
              manufacturer = "Gigabyte Technology Co., Ltd.";
              product = "Z790 AORUS ELITE AX";
              version = "Default string";
              serial = "Default string";
              family = "Z790 MB";
            };
          };

          gpuModule = "amdgpu";

          pciDevices = [
            {
              type = "pci";
              mode = "subsystem";
              managed = true;
              source = {
                domain = "0x0000";
                bus = "0x03";
                slot = "0x00";
                function = "0x0";
              };
            }
            {
              type = "pci";
              mode = "subsystem";
              managed = true;
              source = {
                domain = "0x0000";
                bus = "0x03";
                slot = "0x00";
                function = "0x1";
              };
            }
            {
              type = "pci";
              mode = "subsystem";
              managed = true;
              source = {
                domain = "0x0000";
                bus = "0x00";
                slot = "0x14";
                function = "0x0";
              };
            }
          ];
        };
      };
    };
  };
}
