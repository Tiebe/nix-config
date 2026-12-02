{
  config,
  lib,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.tiebe.system.boot.eac;
  darlings = config.tiebe.system.boot.darlings;
in {
  # No EAC service is installed: its authorization/state protocol remains unverified.
  # Do not manufacture state or modify TPM ownership to make diagnostics pass.
  config = mkIf (darlings.enable && cfg.enable) {};
}
