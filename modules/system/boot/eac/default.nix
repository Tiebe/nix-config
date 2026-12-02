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
in {
  imports = [./darlings.nix];

  options.tiebe.system.boot.eac = {
    enable = mkEnableOption "the experimental upstream-signed EAC specialisation (does not install a bootloader)";
    active = mkOption {
      type = types.bool;
      default = false;
      internal = true;
      description = "Whether this is the EAC specialisation rather than its parent";
    };
  };

  config = lib.mkMerge [
    (mkIf (cfg.enable && !cfg.active) {
      specialisation.eac.configuration = {
        tiebe.system.boot.eac.active = true;
        system.nixos.tags = ["eac-experimental"];
      };
    })
    (mkIf cfg.active {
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
          mkdir -p "$out/EFI/BOOT" "$out/EFI/nixos-eac" "$out/loader/entries"
          cp ${packages.bootloader}/lib/systemd/boot/efi/systemd-bootx64.efi "$out/EFI/BOOT/BOOTX64.EFI"
          cp ${packages.kernel}/bzImage "$out/EFI/nixos-eac/linux.efi"
          cp ${config.system.build.initialRamdisk}/${config.system.boot.loader.initrdFile} "$out/EFI/nixos-eac/initrd"
          cp -r ${packages.certificates}/share/cachyos-eac "$out/certificates"
          cat > "$out/loader/loader.conf" <<'EOF'
          default eac.conf
          timeout 5
          editor no
          auto-entries no
          auto-firmware no
          EOF
          cat > "$out/loader/entries/eac.conf" <<'EOF'
          title NixOS Jupiter (EAC experiment)
          linux /EFI/nixos-eac/linux.efi
          initrd /EFI/nixos-eac/initrd
          options ${commandLine}
          EOF
          # Keep the stage-2 closure alive when this bundle is retained as a GC root.
          ln -s ${config.system.build.toplevel} "$out/system"
          cmp ${packages.kernel}/bzImage "$out/EFI/nixos-eac/linux.efi"
          cmp ${packages.bootloader}/lib/systemd/boot/efi/systemd-bootx64.efi "$out/EFI/BOOT/BOOTX64.EFI"
          sbverify --cert "$out/certificates/cachyos-eac-ca.crt" "$out/EFI/nixos-eac/linux.efi"
          sbverify --cert "$out/certificates/cachyos-eac-ca.crt" "$out/EFI/BOOT/BOOTX64.EFI"
        '';
    })
  ];
}
