# reNix's library, as reNix.lib
{ lib, inputs }:

let
  cross = import ./cross.nix { inherit lib; inherit (inputs) nixpkgs; };
  crossQt = import ./cross.nix { inherit lib; nixpkgs = inputs.nixpkgs-qt; };

  contentAddressed = drv: drv.overrideAttrs {
    __contentAddressed = true;
    outputHashMode = "recursive";
    outputHashAlgo = "sha256";
  };

  nativePackages = import ../packages { inherit lib inputs; pkgs = cross.native; };
  crossPackages = lib.mapAttrs
    (name: drv: lib.overrideDerivation drv (_: { inherit (nativePackages.${name}) name; }))
    (removeAttrs (import ../packages {
      inherit lib inputs;
      inherit (cross) pkgs;
      qtPkgs = crossQt.pkgs;
    }) [ "reterm" ]);
in
{
  # importDir { dir; except ? [ ]; }: every module in dir, for `imports`
  importDir = import ./import-dir.nix { inherit lib; };

  # packagesFor pkgs: reNix's packages (packages/), built with pkgs. Those a
  # PC can cross-compile are content-addressed: a PC publishes its cross
  # builds as their outputs (crossPackages, deploy/), and a tablet builds them
  # itself only without one.
  packagesFor =
    pkgs:
    lib.mapAttrs (name: drv: if crossPackages ? ${name} then contentAddressed drv else drv)
      (import ../packages { inherit lib pkgs inputs; });

  # crossPackages: those packages, cross-compiled on an x86_64 PC
  # (lib/cross.nix), each byte-identical to its native build and under its
  # name. Not reTerm yet, which its own flake builds.
  inherit crossPackages;

  inherit contentAddressed;

  # cross.callPackage f args: f built for the tablets on an x86_64 PC,
  # byte-identical to its native build (lib/cross.nix); crossQt, the same
  # for nixpkgs-qt
  inherit cross crossQt;

  # vellumPackagesFor pkgs: Vellum's packages and subpackages, by name,
  # built from their VELBUILDs (lib/vellum)
  vellumPackagesFor = pkgs: import ./vellum {
    inherit lib pkgs;
    inherit (inputs) vellum;
    index = lib.importJSON ../vellum/index.json;
  };
}
