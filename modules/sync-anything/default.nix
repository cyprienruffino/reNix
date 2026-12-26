# Syncing any file between tablets, through reMarkable's cloud
# (https://github.com/cyprienruffino/remarkable-sync-anything):
#
#   remarkable.syncAnything = {
#     enable = true;
#     paths = [ ".local/share/score/scores" ];   # below /home/root
#   };
#
# This installs its xovi extension, which syncs while xovi runs, and its
# AppLoad app, and declares the paths (in
# ~/.config/remarkable-sync-anything/synced.d/nix.json). Paths added from
# the app are kept apart (user.json), and other modules can add paths here.
# It needs xovi, qt-resource-rebuilder and AppLoad; after a switch that
# installs or updates it, run ~/xovi/start.
{ config, lib, ... }:

let
  cfg = config.remarkable.syncAnything;
  pkg = config.remarkable.packages.remarkable-sync-anything.package;
  # As the engine checks: relative, without empty, . or .. parts
  safe = path: path != "" && !lib.hasPrefix "/" path
    && lib.all (part: part != "" && part != "." && part != "..") (lib.splitString "/" (lib.removeSuffix "/" path));
in
{
  options.remarkable.syncAnything = {
    enable = lib.mkEnableOption "remarkable-sync-anything: files synced between tablets through reMarkable's cloud";
    paths = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ ".local/share/score/scores" ];
      description = ''
        Files and folders to sync, relative to /home/root (a folder: all
        the files below it). Declare them on each tablet that should have
        them. xochitl's documents, the tablet's keys and xochitl's settings
        are refused.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = lib.all safe cfg.paths;
        message = "remarkable.syncAnything.paths: paths are relative to /home/root, without . or .. (${lib.concatStringsSep ", " (lib.filter (p: !safe p) cfg.paths)})";
      }
      {
        assertion = config.remarkable.xovi.extensions ? qt-resource-rebuilder && config.remarkable.xovi.extensions ? appload;
        message = "remarkable.syncAnything needs remarkable.xovi.extensions.qt-resource-rebuilder and .appload";
      }
    ];

    # The catalogue's extension (modules/xovi adds it to remarkable.packages),
    # and the app, its second output
    remarkable.xovi.extensions.remarkable-sync-anything = { };
    remarkable.appload.apps.remarkable-sync-anything.package = pkg.app;

    home.file.".config/remarkable-sync-anything/synced.d/nix.json".text =
      builtins.toJSON { paths = lib.unique cfg.paths; };
  };
}
