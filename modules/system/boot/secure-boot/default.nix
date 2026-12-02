{
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.tiebe.system.boot.secureBoot;

  # Lanzaboote v1.2.0, commit c1c5edd31802d181c8aa2c71588995d93425d650.
  # The standalone package expression uses its own hash-pinned crane/rust-overlay
  # sources with our existing pkgs; this does not add project flake inputs.
  source = builtins.fetchTarball {
    url = "https://github.com/nix-community/lanzaboote/archive/refs/tags/v1.2.0.tar.gz";
    sha256 = "sha256-sr4Kfp6yaXUeyKL6n0Y8/ElcR3momIRC20HFc+LF22s=";
  };
  upstreamLzbt = (import source {inherit pkgs;}).packages.lzbt;
  guardedLzbt = import ./installer.nix {inherit lib pkgs cfg upstreamLzbt;};
in {
  imports = [
    "${source}/nix/modules/lanzaboote.nix"
    ./darlings.nix
    ./kernel-image.nix
    ./stage.nix
  ];

  options.tiebe.system.boot.secureBoot = {
    enable = mkEnableOption "installation-time Lanzaboote signing for normal NixOS generations";
    pkiBundle = mkOption {
      type = types.str;
      default = "/persist/secureboot/pki";
      description = ''
        Absolute, canonical PKI directory below /persist/secureboot. Provision
        keys separately, outside Nix: keys/db/db.key is the private signing key
        and keys/db/db.pem its certificate. The PKI directories must be
        root-owned mode 0700 and the private key root-owned mode 0600 or 0400.
        This string is never imported as a Nix path or copied into the store.
      '';
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = lib.hasPrefix "/persist/secureboot/" cfg.pkiBundle;
        message = "secureBoot.pkiBundle must remain below /persist/secureboot, outside the repository and Nix store.";
      }
      {
        assertion = !(config.specialisation ? eac);
        message = "Deploy EAC separately: Lanzaboote signs every specialisation in a normal generation's bootspec.";
      }
      {
        assertion = !(lib.attrByPath ["tiebe" "system" "boot" "eac" "active"] false config);
        message = "Personal Secure Boot signing must be disabled in the upstream-signed EAC configuration.";
      }
    ];

    boot = {
      loader.systemd-boot.enable = lib.mkForce false;
      lanzaboote = {
        enable = true;
        package = lib.mkForce guardedLzbt;
        pkiBundle = cfg.pkiBundle;
        publicKeyFile = lib.mkForce "${cfg.pkiBundle}/keys/db/db.pem";
        privateKeyFile = lib.mkForce "${cfg.pkiBundle}/keys/db/db.key";
        autoGenerateKeys.enable = lib.mkForce false;
        autoEnrollKeys.enable = lib.mkForce false;
        measuredBoot.enable = lib.mkForce false;
        measuredBoot.autoCryptenroll.enable = lib.mkForce false;
        allowUnsigned = lib.mkForce false;
      };
      kernelParams = [
        "lockdown=integrity"
        "module.sig_enforce=1"
      ];
    };

    # NixOS explicitly supplies lsm=, so merely compiling lockdown support is
    # insufficient. Preserve other LSMs and the Nixpkgs BPF-last ordering.
    security.lsm = lib.mkBefore [
      "lockdown"
      "integrity"
    ];
    security.protectKernelImage = true;
  };
}
