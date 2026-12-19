# reNix's own packages: one folder each, called (callPackage-style) with
# mkAppLoadApp, the source of the same name from reNix's inputs, and
# anything else from pkgs they ask for.
{ lib, pkgs, inputs }:

let
  qtPkgs = inputs.nixpkgs-qt.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  mkAppLoadApp = import ../lib/appload-app.nix { inherit lib pkgs qtPkgs; };
  folders = lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./.);
in
lib.mapAttrs (name: _: pkgs.callPackage ./${name} { inherit mkAppLoadApp; src = inputs.${name}; }) folders
