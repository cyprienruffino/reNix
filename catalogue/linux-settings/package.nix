# linux-settings (https://github.com/cyprienruffino/linux-settings): the
# AppLoad app behind remarkable.linuxSettings (modules/linux-settings), at a
# pinned commit, built with its own package.nix. Fetched at evaluation time
# (builtins.fetchTree, as a flake input is), not by a derivation: importing
# its package.nix from a derivation's output would build during evaluation.
{ callPackage, ... }:

let
  src = builtins.fetchTree {
    type = "github";
    owner = "cyprienruffino";
    repo = "linux-settings";
    rev = "aae8601cfb91e05ff4182cf6c986303fac27559d";
    narHash = "sha256-NRoxXafYSDlPtHhfpKa/smmV7eJWBVOKjWzW3HXFaVU=";
  };
in
callPackage "${src}/package.nix" { src = src.outPath; }
