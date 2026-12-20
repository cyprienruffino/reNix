# reTerm, the terminal: a native (qtfb) AppLoad app, on rMlib-Paper-Pro and
# ghostty-vt (reNix's libraries)
{ callPackage, src, ... }:

callPackage "${src}/package.nix" { }
