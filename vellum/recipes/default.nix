# reNix's own recipes, for the few Vellum packages whose VELBUILD can't build
# here: they install tools with apt-get or download during build(). Each
# stands in for Vellum's package of the same name (remarkable.vellum.packages),
# with the same files, and reNix keeps it up to date: a switch says so.
#
# A recipe is a function of { lib, pkgs, target, qtPkgs, mkRecipe }, giving
# mkRecipe's derivation. target is the tablet's side of pkgs (pkgs itself on
# an arm64 machine, cross from an x86_64 one).
{ lib, pkgs, qtPkgs, toolchainFeatures }:

let
  target = if pkgs.stdenv.buildPlatform.isAarch64 then pkgs else pkgs.pkgsCross.aarch64-multiplatform;

  # A package's derivation: its files in $out/home/root (installPhase), and
  # the metadata lib/vellum's packages have (share/renix/vellum), for
  # modules/vellum. depends as Vellum's (other packages, remarkable-os ranges).
  mkRecipe = { pname, version, depends ? [ ], description, homepage, license, ... }@args:
    pkgs.stdenvNoCC.mkDerivation (removeAttrs args [ "depends" "description" "homepage" "license" ] // {
      # Built by reNix's CI, like Vellum's compiled packages
      requiredSystemFeatures = toolchainFeatures;
      dontFixup = true;
      preBuild = ''
        echo "reNix: ${pname} is built from reNix's own recipe (vellum/recipes/${pname}), not Vellum's"
      '' + args.preBuild or "";
      postInstall = (args.postInstall or "") + ''
        meta=$out/share/renix/vellum
        mkdir -p "$meta/hooks"
        : > "$meta/outside"
        (cd $out/home/root && find . -mindepth 1 -type d -empty) > "$meta/dirs"
      '';
      passthru = (args.passthru or { }) // {
        vellum = { pkg = pname; inherit depends; hooks = [ ]; units = [ ]; compiled = true; recipe = "reNix"; };
      };
      meta = { inherit description homepage license; platforms = [ "aarch64-linux" ]; };
    });

  call = path: import path { inherit lib pkgs target qtPkgs mkRecipe; };
in
{
  netsurf = call ./netsurf;
  trmnl-remarkable = call ./trmnl-remarkable;
}
