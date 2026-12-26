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
    rev = "300fd6495f85634f851b57ca2c8bd6f13c2392de";
    narHash = "sha256-5BZdnhBwaf6kgFU//iyHT8asPWaftQ7HeDoIZrXKMog=";
  };
in
callPackage "${src}/package.nix" { src = src.outPath; }
