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
    rev = "3ffdf623f7de1ad2c7ed667d4fe3cd57a8c81ac7";
    narHash = "sha256-dPrLLGo+mSZHH/a3b712+4AManHL5KiwDItdQ7ULpg4=";
  };
in
callPackage "${src}/package.nix" { src = src.outPath; }
