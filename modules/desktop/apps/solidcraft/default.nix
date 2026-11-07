{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.tiebe.desktop.apps.solidcraft;
in {
  imports = [./darlings.nix];

  options.tiebe.desktop.apps.solidcraft = {
    enable = mkEnableOption "SolidCraft parametric CAD and its MCP CLI";
  };

  config = mkIf cfg.enable {
    environment.systemPackages = [inputs.solidcraft.packages.${pkgs.stdenv.hostPlatform.system}.default];
  };
}
