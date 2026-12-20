# reNix's own packages: one folder each, called (callPackage-style) with
# mkAppLoadApp, mkXoviExtension, the source of the same name from reNix's
# inputs (if any), and anything else from pkgs and libraries they ask for.
#
# pkgs and qtPkgs (nixpkgs-qt's, for what must match xochitl's Qt) are the
# tablet's packages, or lib.cross's and lib.crossQt's to cross-compile them.
# libraries: reNix's libraries (lib/default.nix), as they're linked against.
{
  lib,
  pkgs,
  inputs,
  qtPkgs ? inputs.nixpkgs-qt.legacyPackages.${pkgs.stdenv.hostPlatform.system},
  libraries ? { },
}:

let
  mkAppLoadApp = import ../lib/appload-app.nix { inherit lib pkgs qtPkgs; };
  mkXoviExtension = import ../lib/xovi-extension.nix { inherit lib qtPkgs; };
  scope = pkgs // libraries // { callPackage = lib.callPackageWith scope; };
  folders = lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./.);
in
lib.mapAttrs (name: _: scope.callPackage ./${name} { inherit mkAppLoadApp mkXoviExtension; src = inputs.${name} or null; }) folders
