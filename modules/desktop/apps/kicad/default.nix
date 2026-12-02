{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.tiebe.desktop.apps.kicad;
in {
  imports = [./darlings.nix];

  options = {
    tiebe.desktop.apps.kicad = {
      enable = mkEnableOption "KiCad EDA suite";
    };
  };

  config = mkIf cfg.enable {
    environment.systemPackages = [pkgs.kicad];
  };
}
