{
  config,
  lib,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.tiebe.system.boot.secureBoot;
  darlings = config.tiebe.system.boot.darlings;
in {
  config = mkIf (darlings.enable && cfg.enable) {
    # The PKI is already stored directly on /persist; do not bind-mount it
    # through the ephemeral root or provision keys during activation.
    fileSystems."/persist".neededForBoot = true;
  };
}
