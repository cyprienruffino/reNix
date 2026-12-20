# xovi extensions, each linked into ~/xovi/extensions.d/<name>.so:
#
#   remarkable.xovi.extensions.rm-sdk.src = inputs.rm-sdk;     # its source
#   remarkable.xovi.extensions.other.package = <a package>;    # $out/other.so
#
# reNix builds an extension from its source's package.nix (remarkable.packages),
# with mkXoviExtension.
#
# xovi loads extensions when xochitl starts: after a switch that changes
# them, run ~/xovi/start (it restarts xochitl, closing what's open). An
# extension installed by hand is moved aside to ~/.local/state/renix/replaced/
# first, never deleted.
{ config, lib, pkgs, renix, ... }:

let
  registry = config.remarkable.packages;
  cfg = config.remarkable.xovi;
  recipe = name: src:
    if builtins.pathExists "${src}/package.nix" then "${src}/package.nix"
    else throw "remarkable.xovi.extensions.${name}: its src has no package.nix";
  enabled = lib.filterAttrs (_: ext: ext.enable) cfg.extensions;
  extFile = name: "xovi/extensions.d/${name}.so";
in
{
  options.remarkable.xovi.extensions = lib.mkOption {
    description = "xovi extensions, by name";
    default = { };
    type = lib.types.attrsOf (lib.types.submodule ({ name, config, ... }: {
      options = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether to install this extension";
        };
        src = lib.mkOption {
          type = lib.types.raw;
          default = null;
          example = lib.literalExpression "inputs.rm-sdk";
          description = "The extension's source (a flake input, a path), with a package.nix";
        };
        package = lib.mkOption {
          type = lib.types.package;
          default =
            if config.src != null then registry.${name}.package
            else throw "remarkable.xovi.extensions.${name}: set its src (or package)";
          defaultText = lib.literalMD "reNix's build of src";
          description = "A package with the extension as $out/<name>.so";
        };
      };
    }));
  };

  config = lib.mkIf (enabled != { }) {
    remarkable.packages = lib.mapAttrs (name: ext: { inherit (ext) src; recipe = recipe name ext.src; })
      (lib.filterAttrs (_: ext: ext.src != null) enabled);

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
