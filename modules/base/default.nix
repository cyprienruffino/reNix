# What every tablet needs: root's home, home-manager itself, and Nix's
# single-user settings. These take over the nix.conf the installer wrote:
# Nix runs as root with no daemon, so there are no nixbld build users.
{ pkgs, lib, ... }:

{
  home.username = lib.mkDefault "root";
  home.homeDirectory = lib.mkDefault "/home/root";

  programs.home-manager.enable = lib.mkDefault true;

  nix = {
    package = lib.mkDefault pkgs.nix;
    settings = {
      build-users-group = "";
      experimental-features = [ "nix-command" "flakes" ];
    };
  };
}
