# remarkable-sync-anything (https://github.com/cyprienruffino/remarkable-sync-anything):
# the xovi extension and AppLoad app behind remarkable.syncAnything
# (modules/sync-anything), at a pinned commit, built with its own
# package.nix. Fetched at evaluation time (builtins.fetchTree, as a flake
# input is), not by a derivation: importing its package.nix from a
# derivation's output would build during evaluation.
{ callPackage, ... }:

let
  src = builtins.fetchTree {
    type = "github";
    owner = "cyprienruffino";
    repo = "remarkable-sync-anything";
    rev = "5a5e90510e3b753daa05e4123892310bee9e9c12";
    narHash = "sha256-d9R6Y9QK4B0zhv5u7HHmVMdytswY9mWrUGn4i1xDi54=";
  };
in
callPackage "${src}/package.nix" { src = src.outPath; }
