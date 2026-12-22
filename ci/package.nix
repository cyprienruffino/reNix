# What a repo's CI builds for reNix's binary cache: its packages, exactly as
# a tablet's config gets them with this reNix (same nixpkgs, same source,
# same recipe), so that the tablet downloads them instead of building them.
#
#   kind = "appload" | "xovi": an AppLoad app or xovi extension, name, from
#     its source (remarkable.appload.apps.<name>.src = <source>)
#   kind = "flake": the flake's renixPackages, the entries its home-manager
#     module declares to remarkable.packages (reTerm's), and for reNix, the
#     Vellum packages that compile (vellum/toolchains)
#   source: the repo, as a flake reference with its revision, as the config's
#     input locks it (e.g. github:owner/repo/<rev>)
#
# Gives the builds' derivations, by name (.github/workflows/package.yml).
{ reNix, kind, source, name ? null }:

let
  pkgs = reNix.inputs.nixpkgs.legacyPackages.aarch64-linux;
  src = builtins.fetchTree source;
  entries =
    if kind == "appload" then { ${name} = { inherit src; recipe = reNix.lib.appRecipe src; }; }
    else if kind == "xovi" then { ${name} = { inherit src; recipe = reNix.lib.xoviRecipe name src; }; }
    else if kind == "flake" then (builtins.getFlake source).renixPackages
    else throw "ci/package.nix: unknown kind ${kind}";
  # And for reNix itself, Vellum's packages that compile (oxide...): built
  # once here, not on the tablets. One derivation builds all of a VELBUILD's
  # packages.
  vellum = if kind == "flake" then (builtins.getFlake source).legacyPackages.aarch64-linux.vellum or { } else { };
  compiled = pkgs.lib.mapAttrs' (_: p: pkgs.lib.nameValuePair "vellum-${p.passthru.vellum.pkg}" p.drvPath)
    (pkgs.lib.filterAttrs (_: p: p.passthru.vellum.compiled or false) vellum);
in
builtins.mapAttrs (_: drv: drv.drvPath) (reNix.lib.packagesFor pkgs entries) // compiled
