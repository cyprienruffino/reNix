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
    rev = "614553422ab803fb82186d251eb456ffeb225562";
    narHash = "sha256-xJkc4Oe6iK0Js7JUfhAO9ac/ujh1b4uci/ZiaiqIs50=";
  };
in
callPackage "${src}/package.nix" { src = src.outPath; }
