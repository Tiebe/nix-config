{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  ...
}: {
  imports = [../../modules];

  config.security.sudo.extraRules = [
    {
      users = ["tiebe"];
      commands = [
        {
          command = "ALL";
          # SETENV too: the %wheel rule above grants it, and sudo applies the
          # last matching rule, so omitting it here would break `sudo -E`.
          options = ["NOPASSWD" "SETENV"];
        }
      ];
    }
  ];

  config.tiebe = {
    base = {
      age.enable = true;
      locale.enable = true;
      nix.enable = true;
    };

    system = {
      boot = {
        systemd-boot.enable = true;
        plymouth.enable = false;
        darlings.enable = true;
        # evictDarlings.enable = true;
      };

      networking = {
        network.enable = true;
        wifi.enable = true;
        bluetooth.enable = true;
        tailscale.enable = true;
        wireguard.enable = true;
      };

      users.tiebe = {
        enable = true;
        email.enable = true;
      };

      users.robbin.enable = true;
      sound.enable = true;
      sound.deepFilter.enable = true;
    };

    theme.catppuccin.enable = true;

    desktop = {
      plasma.enable = false;

      hyprland = {
        enable = true;

        # Lock screen and idle handling come from DankMaterialShell.
        idle.enable = false;
        lock.enable = false;

        animations.enable = true;
        binds.enable = true;
        windowrules.enable = true;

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
        discord.enable = true;
        discord.vencord = true;
        # vencord.enable = true;
        # legcord.enable = true;
        vscode.enable = true;
        firefox.enable = true;
        wezterm.enable = true;
        media.enable = true;
        music-assistant.enable = true;
        nuvio.enable = true;
        parsec.enable = true;
        office.enable = true;
        thunderbird.enable = true;
        #bitwarden.enable = true;
        steam.enable = true;
        intellij.enable = true;
        kicad.enable = true;
        localsend.enable = true;
        lmstudio.enable = true;
        opencode.enable = true;
        # forgecode.enable = true;
        # DankMaterialShell's spotlight launcher replaces rofi.
        rofi.enable = false;
        claude-code.enable = true;
        codex.enable = true;
        omp.enable = true;
        solidcraft.enable = true;
        remanager.enable = true;
        stremio.enable = true;
        frameforge.enable = false;
      };
    };

    terminal = {
      zsh.enable = true;
      utils = {
        basic.enable = true;
        advanced.enable = true;
        reverse-engineering.enable = true;
        fastfetch.enable = true;
        helix.enable = true;
      };
    };

    services = {
      #winapps.enable = true;
      #docker.enable = true;
      podman.enable = true;
      printing.enable = true;
      fingerprint.enable = true;
      gpg.enable = true;
      nova-chatmix.enable = false;
      #lorri.enable = true;
      #variety.enable = true;
      devenv.enable = true;
      nextcloud.enable = true;
      waydroid.enable = true;
      # zerogravity.enable = true;
      ssh-server.enable = true;
    };
  };
}
