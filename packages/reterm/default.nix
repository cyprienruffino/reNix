# reTerm, the terminal, from its own flake: a native (qtfb) AppLoad app
{ src, stdenv, ... }:

src.packages.${stdenv.hostPlatform.system}.reterm
