{
  description = "Tiebe's nix config";

  inputs = {
    # Nixpkgs
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-small.url = "github:NixOS/nixpkgs/nixos-unstable-small";

    # Home manager
    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    plasma-manager = {
      url = "github:pjones/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    agenix = {
      url = "github:yaxitech/ragenix";
      inputs.nixpkgs.follows = "nixpkgs";
      # ragenix pins rust-overlay 59c45eb, whose lib/mk-aggregated.nix reads the
      # `stdenv.isLinux` alias that nixpkgs dropped for the aggregated toolchain
      # stdenv. Upstream rust-overlay fixed it (stdenv.hostPlatform.isLinux), and
      # ragenix has not re-locked since 2025-10-30, so override the transitive pin.
      # Drop this once ragenix bumps its own flake.lock.
      # git+https, not github:, so re-locking does not need the GitHub API.
      inputs.rust-overlay.url = "git+https://github.com/oxalica/rust-overlay";
    };

    nixos-generators = {
      url = "github:nix-community/nixos-generators";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    winapps = {
      url = "github:winapps-org/winapps";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix = {
      url = "github:danth/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL/main";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixcord = {
      url = "github:FlameFlag/nixcord";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hyprland = {
      url = "github:hyprwm/Hyprland";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dank-material-shell = {
      url = "github:AvengeMedia/DankMaterialShell";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixvirt = {
      url = "https://flakehub.com/f/AshleyYakeley/NixVirt/0.5.0.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    catppuccin.url = "github:catppuccin/nix";
    nvf.url = "github:notashelf/nvf";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/release";

    opencode.url = "github:anomalyco/opencode";
    opencode.inputs.nixpkgs.follows = "nixpkgs";

    forgecode.url = "github:antinomyhq/forge";
    forgecode.inputs.nixpkgs.follows = "nixpkgs";

    # Do NOT follow this repo's nixpkgs here: omp's rust-overlay dependency
    # (used to build its pinned Rust toolchain) breaks against very recent
    # nixpkgs-unstable revisions (`stdenv.isLinux` removed from rust-overlay's
    # `mk-aggregated.nix`). Let omp use its own tested, pinned nixpkgs.
    omp.url = "github:can1357/oh-my-pi";

    claude-desktop.url = "github:aaddrick/claude-desktop-debian";
    claude-desktop.inputs.nixpkgs.follows = "nixpkgs";

    codex-desktop-linux.url = "github:ilysenko/codex-desktop-linux";
    codex-desktop-linux.inputs.nixpkgs.follows = "nixpkgs";

    solidcraft.url = "github:tangency-labs/solidcraft/main";

    fusion360-installer-src = {
      url = "git+https://codeberg.org/cryinkfly/Autodesk-Fusion-360-on-Linux?ref=main";
      flake = false;
    };
  };

  outputs = {
    self,
    nixpkgs,
    nixpkgs-small,
    home-manager,
    agenix,
    winapps,
    stylix,
    catppuccin,
    nvf,
    nixvirt,
    nixos-hardware,
    disko,
    claude-desktop,
    ...
  } @ inputs: let
    inherit (self) outputs;
    systems = [
      "x86_64-linux"
    ];
    forAllSystems = nixpkgs.lib.genAttrs systems;
    eacPkgs = import nixpkgs {
      system = "x86_64-linux";
      config.allowUnfree = true;
    };
    eacPackages = import ./modules/system/boot/eac/packages.nix {pkgs = eacPkgs;};
    jupiterBase = nixpkgs.lib.nixosSystem {
      specialArgs = {inherit inputs outputs;};
      modules = [./hosts/jupiter];
    };
    # Evaluate EAC independently, without a dependency on its own deployment hook.
    jupiterEac =
      (jupiterBase.extendModules {
        modules = [
          {
            tiebe.system.boot.eac = {
              enable = true;
              internal.autoUpdate = nixpkgs.lib.mkForce false;
            };
          }
        ];
      }).config.specialisation.eac.configuration;
  in {
    overlays = import ./overlays {inherit inputs;};
    formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.alejandra);

    nixosConfigurations = {
      jupiter = jupiterBase.extendModules {
        modules = [
          {
            tiebe.system.boot.eac.internal.bundle = jupiterEac.system.build.eacBootBundle;
          }
        ];
      };

      pluto = nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs outputs;};
        modules = [./hosts/pluto];
      };

      victoria = nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs outputs;};
        modules = [./hosts/victoria];
      };

      mercury = nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs outputs;};
        modules = [./hosts/mercury];
      };

      victoria-test-vm = nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs outputs;};
        modules = [./hosts/victoria/vm.nix];
      };
    };

    packages.x86_64-linux = {
      eac-kernel = eacPackages.kernel;
      eac-bootloader = eacPackages.bootloader;
      eac-certificates = eacPackages.certificates;
      eac-service-installer = eacPackages.serviceInstaller;
      eac-diagnostics = import ./modules/system/boot/eac/diagnostics.nix {
        pkgs = eacPkgs;
        packages = eacPackages;
      };
      jupiter-eac = jupiterEac.system.build.toplevel;
      jupiter-eac-initrd = jupiterEac.system.build.initialRamdisk;
      jupiter-eac-boot = jupiterEac.system.build.eacBootBundle;
      eac-deploy = self.nixosConfigurations.jupiter.config.system.build.eacDeploy;
      eac-prepare-enrollment = self.nixosConfigurations.jupiter.config.system.build.eacPrepareEnrollment;
      jupiter-secureboot = self.nixosConfigurations.jupiter.config.system.build.toplevel;
      jupiter-secureboot-stage = self.nixosConfigurations.jupiter.config.system.build.secureBootStage;
      jupiter-secureboot-sbctl-config = self.nixosConfigurations.jupiter.config.system.build.secureBootSbctlConfig;
    };

    # VM image for testing erase darlings
    packages.x86_64-linux.victoria-test-vm-image = inputs.nixos-generators.nixosGenerate {
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      modules = [./hosts/victoria/vm.nix];
      format = "vm";
    };

    # Installer ISO with erase-your-darlings support
    packages.x86_64-linux.installer-iso = inputs.nixos-generators.nixosGenerate {
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      modules = [
        "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
        disko.nixosModules.disko
        ./hosts/installer
        ./hosts/installer/disko.nix
        ./hosts/installer/install-script.nix
        ./hosts/installer/persist-setup.nix
        {
          tiebe.installer.enable = true;
        }
      ];
      format = "iso";
    };

    # Checks for CI validation
    checks = forAllSystems (system: let
      pkgs = nixpkgs.legacyPackages.${system};
    in {
      # Verify all NixOS configurations evaluate
      jupiter = self.nixosConfigurations.jupiter.config.system.build.toplevel;
      pluto = self.nixosConfigurations.pluto.config.system.build.toplevel;
      victoria = self.nixosConfigurations.victoria.config.system.build.toplevel;
      mercury = self.nixosConfigurations.mercury.config.system.build.toplevel;
      victoria-test-vm = self.nixosConfigurations.victoria-test-vm.config.system.build.toplevel;
    });
  };
}
