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
    rev = "c2678703697a1974edb6eaec940d8caeec110db8";
    narHash = "sha256-ijgzPtIw9t6H6NxvtB/G6P4f7GFviQcTR5NkLlebyN4=";
  };
in
callPackage "${src}/package.nix" { src = src.outPath; }
