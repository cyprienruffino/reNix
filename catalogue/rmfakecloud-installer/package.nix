# rmfakecloud-installer (https://github.com/cyprienruffino/rmfakecloud-installer):
# the AppLoad app behind remarkable.rmfakecloud (modules/rmfakecloud), at a
# pinned commit, built with its own package.nix. Fetched at evaluation time
# (builtins.fetchTree, as a flake input is), not by a derivation: importing
# its package.nix from a derivation's output would build during evaluation.
{ callPackage, ... }:

let
  src = builtins.fetchTree {
    type = "github";
    owner = "cyprienruffino";
    repo = "rmfakecloud-installer";
    rev = "e0f07719a52607d0276422bd97fe5dbe2c04a034";
    narHash = "sha256-8+SvW8tdAPkOo7Y6RLV04CHqWQFGax8S34aAQ1+UIr4=";
  };
in
callPackage "${src}/package.nix" { src = src.outPath; }
