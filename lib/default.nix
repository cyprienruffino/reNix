# reNix's library, as reNix.lib
{ lib, inputs }:

{
  # importDir { dir; except ? [ ]; }: every module in dir, for `imports`
  importDir = import ./import-dir.nix { inherit lib; };

  # packagesFor pkgs: reNix's packages (packages/), built with pkgs
  packagesFor = pkgs: import ../packages { inherit lib pkgs inputs; };

  # cross.callPackage f args: f built for the tablets on an x86_64 PC,
  # byte-identical to its native build (lib/cross.nix)
  cross = import ./cross.nix { inherit lib; inherit (inputs) nixpkgs; };

  # vellumPackagesFor pkgs: Vellum's packages and subpackages, by name,
  # built from their VELBUILDs (lib/vellum)
  vellumPackagesFor = pkgs: import ./vellum {
    inherit lib pkgs;
    inherit (inputs) vellum;
    index = lib.importJSON ../vellum/index.json;
  };
}
