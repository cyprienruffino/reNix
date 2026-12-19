# reNix's library, as reNix.lib
{ lib, inputs }:

{
  # importDir { dir; except ? [ ]; }: every module in dir, for `imports`
  importDir = import ./import-dir.nix { inherit lib; };

  # packagesFor pkgs: reNix's packages (packages/), built with pkgs
  packagesFor = pkgs: import ../packages { inherit lib pkgs inputs; };
}
