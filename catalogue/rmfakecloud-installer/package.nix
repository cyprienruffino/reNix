# rmfakecloud-installer (https://github.com/cyprienruffino/rmfakecloud-installer):
# the AppLoad app behind remarkable.rmfakecloud (modules/rmfakecloud), at a
# pinned commit, built with its own package.nix
{ callPackage, fetchFromGitHub, ... }:

let
  src = fetchFromGitHub {
    owner = "cyprienruffino";
    repo = "rmfakecloud-installer";
    rev = "2cd4f7fc52ce69c0dbf1ce3747700baf7e761049";
    hash = "sha256-jGkgdSifauFnpYHkZ5FCmTbOERhu7WvsCgM0P72uZ3E=";
  };
in
callPackage "${src}/package.nix" { inherit src; }
