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
    rev = "9f7cbca28ee7f9fff4f63f24ad830f38180ad07e";
    narHash = "sha256-gxYiBfrydo5vmcjc1soHOi5Ov5owcNhUfBh/xDXrXtQ=";
  };
in
callPackage "${src}/package.nix" { src = src.outPath; }
