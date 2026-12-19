# What all your tablets share. Every folder (or .nix file) next to this one
# is a home-manager module, imported automatically.
{ reNix, ... }:

{
  imports = reNix.lib.importDir { dir = ./.; };

  # The release your config was written for: don't change it on upgrades
  home.stateVersion = "26.05";
}
