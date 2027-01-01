# locale-settings (https://github.com/cyprienruffino/locale-settings): the
# AppLoad app behind remarkable.localeSettings (modules/locale-settings), at a
# pinned commit, built with its own package.nix. Fetched at evaluation time
# (builtins.fetchTree, as a flake input is), not by a derivation: importing
# its package.nix from a derivation's output would build during evaluation.
{ callPackage, ... }:

let
  src = builtins.fetchTree {
    type = "github";
    owner = "cyprienruffino";
    repo = "locale-settings";
    rev = "dbb1b7729da1283c2983a54e237ec0f48ac9d916";
    narHash = "sha256-pWa1CyECZES2lFiCJpYxwpGww+H00AT2dnW41QlfI8I=";
  };
in
callPackage "${src}/package.nix" { src = src.outPath; }
