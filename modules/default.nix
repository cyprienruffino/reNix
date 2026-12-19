# reNix's home-manager modules: every folder here
{ lib, ... }:

{
  imports = import ../lib/import-dir.nix { inherit lib; } { dir = ./.; };
}
