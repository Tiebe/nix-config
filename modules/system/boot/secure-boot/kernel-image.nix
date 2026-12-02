{
  config,
  lib,
  options,
  pkgs,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.tiebe.system.boot.secureBoot;
  kernel = config.boot.kernelPackages.kernel;
  completeSources = pkgs.stdenvNoCC.mkDerivation {
    pname = "linux-image-rebuild-source";
    inherit (kernel) version src;
    patches = kernel.patches or [];
    phases = ["unpackPhase" "patchPhase" "installPhase"];
    installPhase = ''
      mkdir "$out"
      cp -a . "$out/"
    '';
  };
  rebuiltImage =
    (config.boot.kernelPackages.rebuildImage {
      modulesTree = config.system.modulesTree;
    }).overrideAttrs (old: {
      # The dev output retains boot-image inputs but omits decoder self-test C
      # sources. Keep the upstream test enabled and use the exact patched source.
      postPatch =
        (old.postPatch or "")
        + ''
          substituteInPlace Makefile \
            --replace-fail "${kernel.dev}/lib/modules/${kernel.modDirVersion}/source/Makefile" \
              "${completeSources}/Makefile"
        '';
      preBuild =
        ''
          ${pkgs.python3Minimal}/bin/python3 - ${config.system.modulesTree}/lib/modules/${kernel.modDirVersion} <<'PY'
          import os
          import pathlib
          import sys
          root = pathlib.Path(sys.argv[1])
          trusted = (root / "modules.cer").read_bytes()
          for directory, children, files in os.walk(root, followlinks=True):
              children[:] = [name for name in children if name not in ("build", "source")]
              for name in files:
                  if name.endswith(".ko.cer"):
                      certificate = pathlib.Path(directory, name)
                      if certificate.read_bytes() not in trusted:
                          raise ValueError(f"module certificate missing from aggregate: {certificate}")
          PY
        ''
        + (old.preBuild or "");
      # Initrd/sysctl consumers still need the unchanged kernel configuration.
      passthru =
        (old.passthru or {})
        // {
          inherit (kernel) config configfile features isModular modDirVersion version;
        };
    });
  rebuiltKernelPath = "${rebuiltImage}/${config.system.boot.loader.kernelFile}";
  originalWriter = options.boot.bootspec.writer.default;
in {
  config = mkIf cfg.enable {
    # kmodigest signs modules without private keys. Embed the aggregated
    # certificates, including the kernel-shipped qrcam driver certificate,
    # before the image is authenticated by the signed Lanzaboote stub.
    # Keep kernelPackages unchanged: modules must still build against the
    # selected CachyOS kernel, not recursively depend on their own aggregate.
    system.build.kernel = lib.mkForce rebuiltImage;
    system.systemBuilderCommands = lib.mkAfter ''
      ln -sfn ${lib.escapeShellArg rebuiltKernelPath} "$out/kernel"
    '';

    # NixOS's writer otherwise records the original, uncertified bzImage even
    # after the toplevel symlink is replaced. Reuse its writer, including all
    # specialisation and initrd-secret handling, and change only this field.
    boot.bootspec.writer = lib.mkForce ''
      ${originalWriter}
      ${pkgs.buildPackages.jq}/bin/jq --arg kernel ${lib.escapeShellArg rebuiltKernelPath} \
        '."org.nixos.bootspec.v1".kernel = $kernel' \
        "$out/boot.json" > "$out/boot.json.tmp"
      mv "$out/boot.json.tmp" "$out/boot.json"
    '';
  };
}
