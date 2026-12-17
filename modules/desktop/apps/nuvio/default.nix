{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.tiebe.desktop.apps.nuvio;
in {
  imports = [./darlings.nix];

  options.tiebe.desktop.apps.nuvio.enable = mkEnableOption "Nuvio Desktop media player";

  config = mkIf cfg.enable {
    environment.systemPackages = [(pkgs.callPackage ./package.nix {})];
  };
}
