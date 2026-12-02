{pkgs}: let
  inherit (pkgs) lib;
  # Evaluation metadata comes from the exact embedded config, checked again at build time.
  configValues = lib.listToAttrs (lib.concatMap (line: let
    match = builtins.match "(CONFIG_[^=]+)=(.*)" line;
  in
    lib.optional (match != null) {
      name = builtins.elemAt match 0;
      value = builtins.elemAt match 1;
    }) (lib.splitString "\n" (builtins.readFile ./kernel.config)));
  kernelConfig =
    rec {
      isSet = option: builtins.hasAttr ("CONFIG_" + option) configValues;
      getValue = option: configValues.${"CONFIG_" + option} or null;
      isYes = option: getValue option == "y";
      isNo = option: getValue option == "n";
      isModule = option: getValue option == "m";
      isEnabled = option: isYes option || isModule option;
      isDisabled = option: !isSet option || isNo option;
    }
    // configValues;
  repository = "https://mirror.cachyos.org/repo/x86_64/cachyos";
  # Keyservers may change ASCII armor without changing the public key. Pin the
  # official keyring archive instead, then require the independently checked fingerprint.
  packageKey =
    pkgs.runCommand "cachyos-package-keyring-20240331" {
      src = pkgs.fetchurl {
        url = "${repository}/cachyos-keyring-20240331-1-any.pkg.tar.zst";
        sha256 = "a0df7a06ddd0f315b46ca9353886f786922083d0a4a4502e440473005a20d6a4";
      };
      nativeBuildInputs = [pkgs.zstd];
    } ''
      tar --zstd -xOf "$src" usr/share/pacman/keyrings/cachyos.gpg > "$out"
    '';
  # Package signatures (OpenPGP) and EFI signatures (X.509) are separate trust layers.
  unpack = name: hash: signatureHash:
    pkgs.runCommand name {
      src = pkgs.fetchurl {
        url = "${repository}/${name}.pkg.tar.zst";
        sha256 = hash;
      };
      signature = pkgs.fetchurl {
        url = "${repository}/${name}.pkg.tar.zst.sig";
        sha256 = signatureHash;
      };
      nativeBuildInputs = with pkgs; [gnupg zstd];
    } ''
      export GNUPGHOME="$TMPDIR/gnupg"
      mkdir -m700 "$GNUPGHOME"
      gpg --batch --import ${packageKey}
      gpg --batch --status-fd 1 --verify "$signature" "$src" > verification
      grep -q '^\[GNUPG:\] VALIDSIG 882DCFE48E2051D48E2562ABF3B607488DB35A47 ' verification
      mkdir "$out"
      tar --zstd -xf "$src" -C "$out"
    '';
  kernelArchive =
    unpack "linux-cachyos-eac-7.3.5-2-x86_64"
    "8b93e82525ec6e6757d6b1d8fb22c61b4709fbb6239aea99117e9df992078bf9"
    "5e12ef906b1ea5a3c22e0107382dc35d01bcbb7dada472ca03f3e63596a7c23d";
  loaderArchive =
    unpack "systemd-boot-cachyos-signed-262.2_1-1-x86_64"
    "5553a8bf9a99c9d92414414e9914fb035608aebf009c379af0d367257aadfca6"
    "3ff0a93582f6fc8addf31c83b0fdd780a9a361d9c56dab183af4ee9b33a503fa";
  certificateArchive =
    unpack "cachyos-eac-signing-key-1-2-any"
    "aa7af8efed0ac20818a0fc423221507242376abab3249bac41524ddf3b4bc48d"
    "b0c23592238ee7e324226ad61d250fa6fe6b89bf2010b41cc4866396b64272a9";
  python = pkgs.python3.withPackages (ps: with ps; [asn1crypto cryptography zstandard]);
  verifier = pkgs.writeText "verify-cachyos-eac.py" ''
    import gzip
    import hashlib
    import pathlib
    import struct
    import sys
    import zstandard
    from asn1crypto import cms
    from cryptography import x509
    from cryptography.hazmat.primitives import hashes
    from cryptography.hazmat.primitives.asymmetric import ec

    def require(condition, message):
        if not condition:
            raise ValueError(message)

    image = pathlib.Path(sys.argv[1]).read_bytes()
    require(hashlib.sha256(image).hexdigest() ==
            "b90c9ea390ecc35832bb64c3ab983d0814416989be64a7d3abce84011f4457d7",
            "kernel is not the pinned upstream signed image")
    start = image.index(b"IKCFG_ST") + 8
    config = gzip.decompress(image[start:image.index(b"IKCFG_ED", start)])
    require(hashlib.sha256(config).hexdigest() ==
            "c162657563924e9f71478ecccf9c4e81ac4f667faa5acabe147db9e94099dd26",
            "unexpected embedded kernel configuration")
    # This offset is bound to the exact image hash above, not a heuristic trust anchor.
    offset = image.index(b"\x28\xb5\x2f\xfd")
    elf = zstandard.ZstdDecompressor().decompress(image[offset:], max_output_size=134217728)
    require(elf.startswith(b"\x7fELF"), "kernel payload is not ELF")
    der = elf[58591496:58592006]
    require(hashlib.sha256(der).hexdigest() ==
            "4a7db81beddd311478db47d416a8ec4fe1fe98e5d125104597631ecfedf5be8a",
            "unexpected built-in module certificate")
    certificate = x509.load_der_x509_certificate(der)

    def verify_module(path):
        data = path.read_bytes()
        if path.suffix == ".zst":
            data = zstandard.ZstdDecompressor().decompress(data, max_output_size=67108864)
        require(data.endswith(b"~Module signature appended~\n"), f"unsigned module: {path}")
        header = data[-40:-28]
        require(header[:8] == b"\x00\x00\x02\x00\x00\x00\x00\x00", f"unknown signature format: {path}")
        size = struct.unpack(">I", header[8:])[0]
        require(0 < size < len(data) - 40, f"invalid signature size: {path}")
        signature = cms.ContentInfo.load(data[-40-size:-40], strict=True)
        require(signature["content_type"].native == "signed_data", f"not CMS: {path}")
        signed = signature["content"]
        require(len(signed["signer_infos"]) == 1, f"unexpected signer count: {path}")
        signer = signed["signer_infos"][0]
        require(signer["sid"].name == "issuer_and_serial_number" and
                signer["sid"].chosen["serial_number"].native == certificate.serial_number,
                f"unexpected module signing key: {path}")
        require(signer["digest_algorithm"]["algorithm"].native == "sha512" and
                signer["signature_algorithm"]["algorithm"].native == "sha512_ecdsa" and
                signer["signed_attrs"].native is None, f"unexpected CMS algorithm: {path}")
        certificate.public_key().verify(signer["signature"].native, data[:-40-size], ec.ECDSA(hashes.SHA512()))

    mode = sys.argv[2]
    if mode == "extract":
        destination = pathlib.Path(sys.argv[3])
        destination.mkdir(parents=True, exist_ok=True)
        (destination / "vmlinux").write_bytes(elf)
        (destination / "config").write_bytes(config)
        (destination / "module-signing.der").write_bytes(der)
    else:
        require(mode in ("tree", "files"), "expected extract, tree or files")
        paths = sorted(pathlib.Path(sys.argv[3]).rglob("*.ko*")) if mode == "tree" else map(pathlib.Path, sys.argv[3:])
        count = 0
        for path in paths:
            verify_module(path)
            count += 1
        require(count > 0, "no module files checked")
        print(f"Verified {count} module signatures against the certificate inside the pinned signed kernel")
  '';
  verifyModules = pkgs.writeShellScriptBin "eac-verify-modules" ''
    exec ${python}/bin/python3 ${verifier} "$@"
  '';
  certificates =
    pkgs.runCommand "cachyos-eac-signing-key-1-2" {
      nativeBuildInputs = [pkgs.openssl];
    } ''
      mkdir -p "$out/share/cachyos-eac"
      cp ${certificateArchive}/usr/share/cachyos-eac/* "$out/share/cachyos-eac/"
      echo '2decb6430e3ad1221a4e6fd32000297f13be51dc76ab76f41f26fe44c5e836ad  '$out/share/cachyos-eac/cachyos-eac-ca.der | sha256sum -c -
      openssl x509 -in "$out/share/cachyos-eac/cachyos-eac-ca.crt" -outform DER -out check.der
      cmp check.der "$out/share/cachyos-eac/cachyos-eac-ca.der"
    '';
  bootloader =
    pkgs.runCommand "systemd-boot-cachyos-signed-262.2_1-1" {
      nativeBuildInputs = [pkgs.sbsigntool];
    } ''
      mkdir -p "$out/lib/systemd/boot/efi"
      cp ${loaderArchive}/usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed "$out/lib/systemd/boot/efi/systemd-bootx64.efi"
      sbverify --cert ${certificates}/share/cachyos-eac/cachyos-eac-ca.crt "$out/lib/systemd/boot/efi/systemd-bootx64.efi"
      cmp ${loaderArchive}/usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed "$out/lib/systemd/boot/efi/systemd-bootx64.efi"
    '';
  version = "7.3.5";
  modDirVersion = "7.3.5-2-cachyos-eac";
  fixedFeatures = {
    efiBootStub = kernelConfig.isYes "EFI_STUB";
    ia32Emulation = kernelConfig.isYes "IA32_EMULATION";
  };
  kernel = lib.makeOverridable ({
    features ? fixedFeatures,
    kernelPatches ? [],
    randstructSeed ? "",
  }:
    assert lib.assertMsg (kernelPatches == [] && randstructSeed == "") "The signed EAC kernel cannot be rebuilt or patched";
    assert lib.assertMsg (features == fixedFeatures) "The signed EAC kernel has fixed features";
      pkgs.runCommand "linux-cachyos-eac-7.3.5-2" {
        outputs = ["out" "dev"];
        nativeBuildInputs = with pkgs; [kmod sbsigntool];
        passthru = {
          inherit version modDirVersion features;
          config = kernelConfig;
          configfile = ./kernel.config;
          isModular = kernelConfig.isYes "MODULES";
          inherit (pkgs) stdenv;
          target = "bzImage";
          buildDTBs = false;
          isLTS = false;
          isZen = false;
          kernelOlder = lib.versionOlder version;
          kernelAtLeast = lib.versionAtLeast version;
        };
        meta = {
          description = "Unmodified, upstream-signed CachyOS EAC kernel and matching modules";
          homepage = "https://github.com/CachyOS/linux-cachyos";
          license = lib.licenses.gpl2Only;
          platforms = ["x86_64-linux"];
        };
      } ''
        mkdir -p "$out/lib/modules" "$dev"
        cp -a ${kernelArchive}/usr/lib/modules/${modDirVersion} "$out/lib/modules/"
        chmod -R u+w "$out/lib/modules"
        cp "$out/lib/modules/${modDirVersion}/vmlinuz" "$out/bzImage"
        cmp ${kernelArchive}/usr/lib/modules/${modDirVersion}/vmlinuz "$out/bzImage"
        sbverify --cert ${certificates}/share/cachyos-eac/cachyos-eac-ca.crt "$out/bzImage"
        ${verifyModules}/bin/eac-verify-modules "$out/bzImage" extract "$dev"
        cmp ${./kernel.config} "$dev/config"
        ${verifyModules}/bin/eac-verify-modules "$out/bzImage" tree "$out/lib/modules/${modDirVersion}"
        for option in EFI_STUB BPF_LSM MODULE_SIG MODULE_SIG_FORCE SECURITY_LOCKDOWN_LSM_EARLY LOCK_DOWN_KERNEL_FORCE_INTEGRITY INTEL_IOMMU INTEL_IOMMU_DEFAULT_ON TCG_TPM TCG_CRB BTRFS_FS; do
          grep -qx "CONFIG_$option=y" "$dev/config"
        done
        for option in IOMMU_DEFAULT_PASSTHROUGH INTEGRITY_MACHINE_KEYRING HIBERNATION ACPI_TABLE_UPGRADE; do
          grep -qx "# CONFIG_$option is not set" "$dev/config"
        done
        # Only dependency indexes are generated; no signed file is rewritten.
        depmod -b "$out" ${modDirVersion}
        diff -r --no-dereference ${kernelArchive}/usr/lib/modules/${modDirVersion}/kernel "$out/lib/modules/${modDirVersion}/kernel"
      '') {};
  serviceInstaller =
    pkgs.runCommand "easyanticheat-eos-setup-0.1.7" {
      src = pkgs.fetchurl {
        url = "https://modules-cdn.eac-prod.on.epicgames.com/service/linux_x64/easyanticheat_eos_setup";
        hash = "sha256-98oWSxibiBl+2KcEG65UMQ9R2FntJoU8g3A+G+jUWAw=";
      };
      meta = {
        description = "Pristine official EAC installer; not installed or executed automatically";
        license = lib.licenses.unfree;
        platforms = ["x86_64-linux"];
      };
    } ''
      mkdir -p "$out/bin"
      cp "$src" "$out/bin/easyanticheat_eos_setup"
      chmod +x "$out/bin/easyanticheat_eos_setup"
      cmp "$src" "$out/bin/easyanticheat_eos_setup"
    '';
in {
  inherit kernel bootloader certificates verifyModules serviceInstaller;
  kernelPackages = pkgs.linuxPackagesFor kernel;
}
