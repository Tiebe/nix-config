{
  lib,
  config,
  pkgs,
  ...
}: let
  cfg = config.tiebe.system.boot.secureBoot;
  lanzaboote = config.boot.lanzaboote;
  keys = lib.escapeShellArgs [
    "--public-key=${toString lanzaboote.publicKeyFile}"
    "--private-key=${toString lanzaboote.privateKeyFile}"
  ];
in {
  config = lib.mkIf cfg.enable {
    # Configuration only, not a key-generation or enrollment action. This can
    # be used with sbctl --config without activating this NixOS generation.
    system.build.secureBootSbctlConfig = (pkgs.formats.yaml {}).generate "sbctl-secureboot.conf" {
      keydir = "${cfg.pkiBundle}/keys";
      guid = "${cfg.pkiBundle}/GUID";
    };

    system.build.secureBootStage = pkgs.writeShellApplication {
      name = "secure-boot-stage";
      runtimeInputs = [
        pkgs.coreutils
        pkgs.util-linux
      ];
      text = ''
        if (( EUID != 0 )); then
          echo "secure-boot-stage must run as root" >&2
          exit 1
        fi
        if (( $# < 1 || $# > 2 )); then
          echo "usage: secure-boot-stage ESP [GENERATION]" >&2
          exit 2
        fi
        target=$1
        shopt -s nullglob
        profiles=(/nix/var/nix/profiles/system-*-link)
        next=1
        for profile in "''${profiles[@]}"; do
          name=$(basename "$profile")
          if [[ $name =~ ^system-([0-9]+)-link$ ]]; then
            number=''${BASH_REMATCH[1]}
            if (( number >= next )); then next=$((number + 1)); fi
          fi
        done
        generation=''${2:-$next}
        if [[ ! $generation =~ ^[1-9][0-9]*$ ]]; then
          echo "GENERATION must be a positive integer" >&2
          exit 2
        fi
        existing="/nix/var/nix/profiles/system-$generation-link"
        if [[ -e "$existing" && $(realpath -e "$existing") != ${lib.escapeShellArg (toString config.system.build.toplevel)} ]]; then
          echo "GENERATION already belongs to a different installed system" >&2
          exit 1
        fi
        if [[ ! -d $target ]]; then
          echo "ESP target must be an existing directory" >&2
          exit 1
        fi
        target=$(realpath -e -- "$target")
        active=$(realpath -e -- ${lib.escapeShellArg config.boot.loader.efi.efiSysMountPoint})
        active_device=$(findmnt --noheadings --raw --output MAJ:MIN --mountpoint "$active") || {
          echo "configured active ESP is not mounted" >&2
          exit 1
        }
        target_device=$(findmnt --noheadings --raw --output MAJ:MIN --target "$target") || {
          echo "target is not a mounted filesystem" >&2
          exit 1
        }
        if [[ $target == "$active" || $target_device == "$active_device" ]]; then
          echo "refusing to stage onto the active ESP" >&2
          exit 1
        fi
        fstype=$(findmnt --noheadings --raw --output FSTYPE --mountpoint "$target") || {
          echo "target must be the root of a mounted scratch filesystem" >&2
          exit 1
        }
        if [[ $fstype != vfat ]]; then
          echo "target filesystem must be vfat" >&2
          exit 1
        fi

        temporary=$(mktemp -d)
        trap 'rm -rf -- "$temporary"' EXIT
        ln -s ${lib.escapeShellArg (toString config.system.build.toplevel)} \
          "$temporary/system-$generation-link"
        profiles+=("$temporary/system-$generation-link")
        export PATH="${config.systemd.package}/lib/systemd:$PATH"
        ${lanzaboote.installCommand} \
          ${keys} \
          "$target" \
          "''${profiles[@]}"
      '';
    };
  };
}
