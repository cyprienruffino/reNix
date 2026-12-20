# reNix's own packages: one folder each, called (callPackage-style) with
# mkAppLoadApp, mkXoviExtension, the source of the same name from reNix's
# inputs (if any), and anything else from pkgs they ask for.
#
# pkgs and qtPkgs (nixpkgs-qt's, for what must match xochitl's Qt) are the
# tablet's packages, or lib.cross's and lib.crossQt's to cross-compile them.
{
  lib,
  pkgs,
  inputs,
  qtPkgs ? inputs.nixpkgs-qt.legacyPackages.${pkgs.stdenv.hostPlatform.system},
}:

let
  mkAppLoadApp = import ../lib/appload-app.nix { inherit lib pkgs qtPkgs; };
  mkXoviExtension = import ../lib/xovi-extension.nix { inherit lib qtPkgs; };
  folders = lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./.);
in
lib.mapAttrs (name: _: pkgs.callPackage ./${name} { inherit mkAppLoadApp mkXoviExtension; src = inputs.${name} or null; }) folders
