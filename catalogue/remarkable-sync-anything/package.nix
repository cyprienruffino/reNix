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
    rev = "605ac23c65736dc5d0a8adef2379399c8c47e4c8";
    narHash = "sha256-Sw2JGHNPjPkS66SqqpkSRo94qHQ17RbBRY3Ioljv1rs=";
  };
in
callPackage "${src}/package.nix" { src = src.outPath; }
