# AppLoad apps, each linked into ~/xovi/exthome/appload/<name>:
#
#   remarkable.appload.apps.rechords.src = inputs.rechords;  # its source
#   remarkable.appload.apps.myapp.package = <a package>;     # a build
#
# reNix builds an app from its source (remarkable.packages): with the
# source's package.nix, or without one, as mkAppLoadApp { src; }.
#
# An app folder already there, installed by hand, is moved aside to
# ~/.local/state/renix/replaced/ first, never deleted: some apps keep their
# settings inside it. After a switch, tap Reload in AppLoad's menu.
{ config, lib, pkgs, renix, ... }:

let
  registry = config.remarkable.packages;
  cfg = config.remarkable.appload;
  # The source's package.nix, else plain mkAppLoadApp
  recipe = src:
    if builtins.pathExists "${src}/package.nix" then "${src}/package.nix"
    else { mkAppLoadApp, src, ... }: mkAppLoadApp { inherit src; };
  enabled = lib.filterAttrs (_: app: app.enable) cfg.apps;
  appDir = name: "xovi/exthome/appload/${name}";
in
{
  options.remarkable.appload.apps = lib.mkOption {
    description = "AppLoad apps, by the name of their folder";
    default = { };
    type = lib.types.attrsOf (lib.types.submodule ({ name, config, ... }: {
      options = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether to install this app";
        };
        src = lib.mkOption {
          type = lib.types.raw;
          default = null;
          example = lib.literalExpression "inputs.rechords";
          description = "The app's source (a flake input, a path), which reNix builds";
        };
        package = lib.mkOption {
          type = lib.types.package;
          default =
            if config.src != null then registry.${name}.package
            else throw "remarkable.appload.apps.${name}: set its src (or package)";
          defaultText = lib.literalMD "reNix's build of src";
          description = "The app's folder, as a package";
        };
      };
    }));
  };

  config = lib.mkIf (enabled != { }) {
    remarkable.packages = lib.mapAttrs (_: app: { inherit (app) src; recipe = recipe app.src; })
      (lib.filterAttrs (_: app: app.src != null) enabled);

    # What's already there is moved aside below, so home-manager's own check
    # needn't refuse it (force)
    home.file = lib.mapAttrs' (name: app:
      lib.nameValuePair (appDir name) { source = app.package; force = true; }) enabled;

    # After the checks (writeBoundary), so a switch that fails them changes
    # nothing; before the links are made
    home.activation.renixAppLoadReplace = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
      for name in ${lib.escapeShellArgs (lib.attrNames enabled)}; do
        dir="$HOME/${appDir "$name"}"
        if { [ -e "$dir" ] || [ -L "$dir" ]; } && ! renixIsHmLink "$dir"; then
          aside="$HOME/.local/state/renix/replaced/$name-$(date +%Y%m%d-%H%M%S)"
          noteEcho "Moving the existing $dir aside, to $aside"
          run mkdir -p "$HOME/.local/state/renix/replaced"
          run mv "$dir" "$aside"
        fi
      done
    '';
  };
}
