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
    rev = "3b87acb3915a40a5d37a832a1fa22c68a7bcc239";
    narHash = "sha256-HhvduDksfk96Xfvjs6L9V1O2iXK5yBDXQxDfc6vIR8I=";
  };
in
callPackage "${src}/package.nix" { src = src.outPath; }
