# Programs to install, from nixpkgs (https://search.nixos.org/packages)
{ pkgs, ... }:

{
  home.packages = with pkgs; [
    htop
  ];
}
