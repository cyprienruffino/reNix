# mkAppLoadApp: an AppLoad app from a CMake project whose install step lays out
# the app's folder (manifest.json, resources.rcc, icon.png, backend/), as our
# apps do. Its QML resources are compiled by the rcc of the tablet's Qt
# version (qtPkgs), which xochitl's Qt reads.
#
#   mkAppLoadApp { src; pname ? <manifest's id>; version ? <from src>; ... }
#
# Any other attribute goes to stdenv.mkDerivation.
{ lib, pkgs, qtPkgs }:

{ src, ... }@args:

let
  manifest = builtins.fromJSON (builtins.readFile "${src}/manifest.json");
in
pkgs.stdenv.mkDerivation ((removeAttrs args [ "nativeBuildInputs" "cmakeFlags" "passthru" "meta" ]) // {
  pname = args.pname or manifest.id;
  version = args.version or "unstable-${src.lastModifiedDate or "0"}";

  nativeBuildInputs = [ pkgs.cmake pkgs.ninja ] ++ args.nativeBuildInputs or [ ];
  # Qt's build tools run on the build machine: rcc (of the tablet's Qt
  # version), and, cross-compiling, those of the Qt an app links against
  cmakeFlags = [ "-DRCC_EXECUTABLE=${qtPkgs.buildPackages.qt6.qtbase}/libexec/rcc" ]
    ++ lib.optional (pkgs.stdenv.buildPlatform != pkgs.stdenv.hostPlatform)
      "-DQT_HOST_PATH=${pkgs.buildPackages.qt6.qtbase}"
    ++ args.cmakeFlags or [ ];

  passthru = { appId = manifest.id; } // args.passthru or { };
  meta = {
    description = manifest.name or manifest.id;
    platforms = [ "aarch64-linux" ];
  } // args.meta or { };
})
