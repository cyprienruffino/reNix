# reTerm, the terminal, installed as an AppLoad app, with its config:
#
#   programs.reterm = {
#     enable = true;
#     settings = { keymap = "auto"; auto-refresh = 1024; };
#   };
#
# settings become ~/.config/reterm/config.toml (see reTerm's README for the
# keys). Left empty, reTerm writes its own default file on its first start.
{ config, lib, pkgs, renix, ... }:

let
  cfg = config.programs.reterm;
  toml = pkgs.formats.toml { };
in
{
  options.programs.reterm = {
    enable = lib.mkEnableOption "reTerm, the terminal";
    package = lib.mkOption {
      type = lib.types.package;
      default = (renix.lib.packagesFor pkgs).reterm;
      defaultText = lib.literalMD "reNix's reTerm";
      description = "reTerm's app folder, as a package";
    };
    settings = lib.mkOption {
      type = toml.type;
      default = { };
      example = { layout = "qwerty"; keymap = "auto"; auto-rotate = true; };
      description = "reTerm's config.toml";
    };
  };

  config = lib.mkIf cfg.enable {
    remarkable.appload.apps.reterm.package = cfg.package;
    xdg.configFile."reterm/config.toml" = lib.mkIf (cfg.settings != { }) {
      source = toml.generate "reterm-config.toml" cfg.settings;
    };
  };
}
