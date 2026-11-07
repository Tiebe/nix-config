{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.tiebe.desktop.apps.solidcraft;
  darlings = config.tiebe.system.boot.darlings;
in {
  config = mkIf (darlings.enable && cfg.enable) {
    home-manager.users.tiebe = {
      config,
      lib,
      ...
    }: let
      persistDir = "/persist${config.xdg.dataHome}/solidcraft";
    in {
      # Linux settings, autosaves, recovery files and control-channel state.
      xdg.dataFile."solidcraft".source = config.lib.file.mkOutOfStoreSymlink persistDir;
      home.activation.createSolidcraftPersistDirs = lib.hm.dag.entryBefore ["writeBoundary"] ''
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/mkdir -p $VERBOSE_ARG ${lib.escapeShellArg persistDir}
      '';
    };
  };
}
