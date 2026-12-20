# AppLoad apps, each linked into ~/xovi/exthome/appload/<name>:
#
#   remarkable.appload.apps.dice.enable = true;             # one of reNix's
#   remarkable.appload.apps.myapp.package = <a package>;    # anything else
#
# An app folder already there, installed by hand, is moved aside to
# ~/.local/state/renix/replaced/ first, never deleted: some apps keep their
# settings inside it. After a switch, tap Reload in AppLoad's menu.
{ config, lib, pkgs, renix, ... }:

let
  cfg = config.remarkable.appload;
  ours = renix.lib.packagesFor pkgs;
  enabled = lib.filterAttrs (_: app: app.enable) cfg.apps;
  appDir = name: "xovi/exthome/appload/${name}";
in
{
  options.remarkable.appload.apps = lib.mkOption {
    description = "AppLoad apps, by the name of their folder";
    default = { };
    type = lib.types.attrsOf (lib.types.submodule ({ name, ... }: {
      options = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether to install this app";
        };
        package = lib.mkOption {
          type = lib.types.package;
          default = ours.${name} or (throw "reNix has no app named ${name}: set remarkable.appload.apps.${name}.package");
          defaultText = lib.literalMD "reNix's package of the same name";
          description = "The app's folder, as a package";
        };
      };
    }));
  };

  config = lib.mkIf (enabled != { }) {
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
