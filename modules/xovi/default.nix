# xovi extensions, each linked into ~/xovi/extensions.d/<name>.so:
#
#   remarkable.xovi.extensions.rm-sdk.enable = true;           # one of reNix's
#   remarkable.xovi.extensions.other.package = <a package>;    # $out/other.so
#
# xovi loads extensions when xochitl starts: after a switch that changes
# them, run ~/xovi/start (it restarts xochitl, closing what's open). An
# extension installed by hand is moved aside to ~/.local/state/renix/replaced/
# first, never deleted.
{ config, lib, pkgs, renix, ... }:

let
  cfg = config.remarkable.xovi;
  ours = renix.lib.packagesFor pkgs;
  enabled = lib.filterAttrs (_: ext: ext.enable) cfg.extensions;
  extFile = name: "xovi/extensions.d/${name}.so";
in
{
  options.remarkable.xovi.extensions = lib.mkOption {
    description = "xovi extensions, by name";
    default = { };
    type = lib.types.attrsOf (lib.types.submodule ({ name, ... }: {
      options = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether to install this extension";
        };
        package = lib.mkOption {
          type = lib.types.package;
          default = ours.${name} or (throw "reNix has no xovi extension named ${name}: set remarkable.xovi.extensions.${name}.package");
          defaultText = lib.literalMD "reNix's package of the same name";
          description = "A package with the extension as $out/<name>.so";
        };
      };
    }));
  };

  config = lib.mkIf (enabled != { }) {
    home.file = lib.mapAttrs' (name: ext: lib.nameValuePair (extFile name) {
      source = "${ext.package}/${name}.so";
      force = true; # what's there is moved aside below
      onChange = ''noteEcho "xovi extension ${name} changed: run ~/xovi/start to load it (restarts xochitl)"'';
    }) enabled;

    # After the checks, before the links (as AppLoad apps)
    home.activation.renixXoviReplace = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
      for name in ${lib.escapeShellArgs (lib.attrNames enabled)}; do
        file="$HOME/xovi/extensions.d/$name.so"
        if { [ -e "$file" ] || [ -L "$file" ]; } && ! renixIsHmLink "$file"; then
          aside="$HOME/.local/state/renix/replaced/$name.so-$(date +%Y%m%d-%H%M%S)"
          noteEcho "Moving the existing $file aside, to $aside"
          run mkdir -p "$HOME/.local/state/renix/replaced"
          run mv "$file" "$aside"
        fi
      done
    '';
  };
}
