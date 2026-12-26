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
    rev = "1e21c15f046379984f4971334f0166252c99eb9a";
    narHash = "sha256-IPoDftUUg7pzjxFeT0J9uMOuV+Sc50Bpyu3zNTYUk+Y=";
  };
in
callPackage "${src}/package.nix" { src = src.outPath; }
