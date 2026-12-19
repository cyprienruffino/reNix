# reNix's library, as reNix.lib
{ lib, inputs }:

{
  # importDir { dir; except ? [ ]; }: every module in dir, for `imports`
  importDir = import ./import-dir.nix { inherit lib; };

  # packagesFor pkgs: reNix's packages (packages/), built with pkgs
  packagesFor = pkgs: import ../packages { inherit lib pkgs inputs; };

  # vellumPackagesFor pkgs: Vellum's packages and subpackages, by name,
  # built from their VELBUILDs (lib/vellum)
  vellumPackagesFor = pkgs: import ./vellum {
    inherit lib pkgs;
    inherit (inputs) vellum;
    index = lib.importJSON ../vellum/index.json;
  };
}
