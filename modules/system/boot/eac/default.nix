{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.tiebe.system.boot.eac;
  packages = import ./packages.nix {inherit pkgs;};
  diagnostics = import ./diagnostics.nix {inherit pkgs packages;};
  commandLine = "init=${config.system.build.toplevel}/init ${toString config.boot.kernelParams}";
  generation = builtins.substring 0 32 (builtins.baseNameOf config.system.build.toplevel);
  payload = builtins.hashString "sha256" "${packages.kernel}/bzImage ${config.system.build.initialRamdisk}";
  deployment = import ./deployment.nix {
    inherit pkgs packages;
    inherit (cfg.internal) espUUID;
  };
  enrollment = import ./enrollment.nix {inherit pkgs packages;};
in {
  imports = [./darlings.nix];

  options.boot.loader.external.installHook = mkOption {
    apply = installHook:
      if cfg.internal.autoUpdate
      then
        lib.getExe (pkgs.writeShellApplication {
          name = "install-signed-nixos-and-eac";
          text = ''
            ${lib.getExe deployment} check \
              --bundle ${cfg.internal.bundle} \
              --esp ${lib.escapeShellArg config.boot.loader.efi.efiSysMountPoint}
            ${lib.escapeShellArg (toString installHook)} "$@"
            ${lib.getExe deployment} install \
              --bundle ${cfg.internal.bundle} \
              --esp ${lib.escapeShellArg config.boot.loader.efi.efiSysMountPoint} \
              --approve-esp-write
          '';
        })
      else installHook;
  };

  options.tiebe.system.boot.eac = {
    enable = mkEnableOption "the experimental upstream-signed EAC specialisation (does not install a bootloader)";
    active = mkOption {
      type = types.bool;
      default = false;
      internal = true;
      description = "Whether this is the EAC specialisation rather than its parent";
    };
    internal = {
      enable = mkEnableOption "the explicit, approval-gated internal ESP deployment tool";
      autoUpdate = mkEnableOption "building and installing EAC alongside normal bootloader updates";
      bundle = mkOption {
        type = types.nullOr types.package;
        default = null;
        description = "Independently evaluated EAC boot bundle, supplied by the flake for automatic updates";
      };
      espUUID = mkOption {
        type = types.str;
        default = "";
        description = "Expected FAT filesystem UUID; deployment refuses other mounted filesystems";
      };
    };
  };

  config = lib.mkMerge [
    (mkIf cfg.internal.enable {
      assertions = [
        {
          assertion = cfg.internal.espUUID != "";
          message = "Internal EAC deployment requires an explicit ESP filesystem UUID";
        }
      ];
      system.build.eacDeploy = deployment;
      system.build.eacPrepareEnrollment = enrollment;
    })
    (mkIf cfg.internal.autoUpdate {
      assertions = [
        {
          assertion = cfg.internal.enable && config.tiebe.system.boot.secureBoot.enable && !cfg.active;
          message = "Automatic EAC deployment requires the normal signed configuration and internal ESP deployment.";
        }
        {
          assertion = cfg.internal.bundle != null;
          message = "Automatic EAC deployment requires an independently evaluated internal boot bundle.";
        }
      ];
    })
    (mkIf (cfg.enable && !cfg.active) {
      specialisation.eac.configuration = {
        tiebe.system.boot.eac.active = true;
        system.nixos.tags = ["eac-experimental"];
      };
    })
    (mkIf cfg.active {
      # Never pass the official EAC images through a personal signing installer.
      tiebe.system.boot.secureBoot.enable = lib.mkForce false;
      assertions =
        [
          {
            assertion = cfg.enable && pkgs.stdenv.hostPlatform.system == "x86_64-linux";
            message = "EAC requires its parent opt-in and the pinned x86_64 kernel";
          }
          {
            assertion = config.boot.extraModulePackages == [];
            message = "The EAC kernel only supports its original upstream-signed module tree";
          }
          {
            assertion = config.boot.initrd.secrets == {};
            message = "The EAC boot bundle cannot export an initrd with deferred secrets";
          }
        ]
        ++ map (requirement: {
          assertion = requirement.assertion packages.kernel.config;
          inherit (requirement) message;
        })
        config.system.requiredKernelConfig;
      boot = {
        kernelPackages = lib.mkForce packages.kernelPackages;
        extraModulePackages = lib.mkForce [];
        # Do not replace inherited root, console, graphics or impermanence options.
        kernelParams = lib.mkAfter [
          "lockdown=integrity"
          "iommu.passthrough=0"
          "intel_iommu=on"
          "module.sig_enforce=1"
          "sysctl.kernel.kexec_load_disabled=1"
        ];
        blacklistedKernelModules = ["v4l2loopback"];
        kernel.sysctl."kernel.kexec_load_disabled" = lib.mkForce 1;
      };
      security.protectKernelImage = true;
      security.lsm = lib.mkForce [
        "landlock"
        "lockdown"
        "yama"
        "integrity"
        "bpf"
      ];
      environment.systemPackages = [diagnostics];

      # This derivation only writes store outputs. It never invokes bootctl or efibootmgr.
      system.build.eacBootBundle =
        pkgs.runCommand "nixos-eac-boot-bundle" {
          nativeBuildInputs = [pkgs.sbsigntool];
          passthru.system = config.system.build.toplevel;
        } ''
          mkdir -p "$out/EFI/cachyos-eac/${payload}" "$out/loader/entries"
          cp ${packages.bootloader}/lib/systemd/boot/efi/systemd-bootx64.efi "$out/EFI/cachyos-eac/systemd-bootx64.efi"
          cp ${packages.kernel}/bzImage "$out/EFI/cachyos-eac/${payload}/linux.efi"
          cp ${config.system.build.initialRamdisk}/${config.system.boot.loader.initrdFile} "$out/EFI/cachyos-eac/${payload}/initrd"
          cp -r ${packages.certificates}/share/cachyos-eac "$out/certificates"
          cat > "$out/loader/entries/cachyos-eac.conf" <<'EOF'
          title NixOS EAC (launch via CachyOS EAC firmware entry)
          sort-key nixos-eac
          linux /EFI/cachyos-eac/${payload}/linux.efi
          initrd /EFI/cachyos-eac/${payload}/initrd
          options ${commandLine}
          EOF
          cat > "$out/layout.json" <<'EOF'
          ${builtins.toJSON {
            format = 2;
            inherit generation payload;
          }}
          EOF
          # A direct GC root created by eac-deploy retains this bundle and stage 2.
          ln -s ${config.system.build.toplevel} "$out/system"
          cmp ${packages.kernel}/bzImage "$out/EFI/cachyos-eac/${payload}/linux.efi"
          cmp ${packages.bootloader}/lib/systemd/boot/efi/systemd-bootx64.efi "$out/EFI/cachyos-eac/systemd-bootx64.efi"
          sbverify --cert "$out/certificates/cachyos-eac-ca.crt" "$out/EFI/cachyos-eac/${payload}/linux.efi"
          sbverify --cert "$out/certificates/cachyos-eac-ca.crt" "$out/EFI/cachyos-eac/systemd-bootx64.efi"
          (cd "$out"; find EFI loader certificates -type f -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
        '';
    })
  ];
}
