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
  rebuiltImage =
    (config.boot.kernelPackages.rebuildImage {
      modulesTree = config.system.modulesTree;
    }).overrideAttrs (old: {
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
    # certificates, including external modules such as qrcam's v4l2loopback,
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
