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
    rev = "c56d297e0cb8fedc66285601f21f300d6d6e0ba6";
    narHash = "sha256-AzoPmvF+v1NxoSD0dnOjP6Iiy2fi5t9cDvRhVVYgyRg=";
  };
in
callPackage "${src}/package.nix" { src = src.outPath; }
