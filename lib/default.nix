# reNix's library, as reNix.lib
{ lib }:

{
  # importDir { dir; except ? [ ]; }: every module in dir, for `imports`
  importDir = import ./import-dir.nix { inherit lib; };
}
