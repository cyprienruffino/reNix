# reTerm: its home-manager module, programs.reterm, is reTerm's own
# (nix/home-manager.nix, see reTerm's README; the flake imports it). reNix
# gives it its build of reTerm.
{ lib, pkgs, renix, ... }:

{
  programs.reterm.package = lib.mkDefault (renix.lib.packagesFor pkgs).reterm;
}
