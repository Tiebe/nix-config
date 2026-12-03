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
    # Public PKI/recovery material and the host age identity persist here.
    # The decrypted db signing key stays under /run, never on the wiped root.
    fileSystems."/persist".neededForBoot = true;
  };
}
