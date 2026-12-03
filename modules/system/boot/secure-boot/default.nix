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
  guardedLzbt = import ./installer.nix {
    inherit lib pkgs cfg upstreamLzbt;
    dbSecret = config.age.secrets.secureBootDb;
    # Signing precedes activation, so bootstrap with the configured host
    # identities, not the store-based YubiKey identity references.
    identityPaths = lib.filter (identity: !lib.hasPrefix "${builtins.storeDir}/" (toString identity)) config.age.identityPaths;
  };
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
        Absolute, canonical public PKI/recovery directory below /persist/secureboot.
        keys/db/db.pem remains the signing certificate. The private signing key
        is managed by agenix under /run, not read from this directory.
        PKI directories must be root-owned mode 0700. This runtime string is
        never imported as a Nix path or copied into the store.
      '';
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = config.tiebe.base.age.enable;
        message = "Normal Secure Boot signing requires agenix for its encrypted db key.";
      }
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

    # PK and KEK exist only in the encrypted catalog, not in age.secrets.
    age.secrets.secureBootDb = {
      file = ../../../../secrets/secure-boot/db.age;
      path = "/run/secureboot-db.key";
      owner = "root";
      group = "root";
      mode = "0400";
      symlink = false;
    };

    boot = {
      loader.systemd-boot.enable = lib.mkForce false;
      lanzaboote = {
        enable = true;
        package = lib.mkForce guardedLzbt;
        pkiBundle = cfg.pkiBundle;
        publicKeyFile = lib.mkForce "${cfg.pkiBundle}/keys/db/db.pem";
        privateKeyFile = lib.mkForce config.age.secrets.secureBootDb.path;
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
