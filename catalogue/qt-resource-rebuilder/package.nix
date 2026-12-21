# qt-resource-rebuilder: rebuilds xochitl's QML resources as they load,
# applying QML patches (qmldiff, in Rust). It needs a hashtab of xochitl's
# QML, built by ~/xovi/rebuild_hashtable once per OS version.
{ lib, mkXochitlLibrary, callPackage, python3, qtPkgs, rustPlatform, cargo, rustc, stdenv, buildPackages, ... }:

let
  src = callPackage ../xovi-extensions/source.nix { };
  xovi = callPackage ../xovi/source.nix { };
  inherit (qtPkgs.qt6) qtbase;
in
mkXochitlLibrary {
  pname = "qt-resource-rebuilder";
  version = "19.0.1";
  inherit src;
  sourceRoot = "${src.name}/qt-resource-rebuilder";

  # src/main.c's testWriteToFile opens with O_CREAT and no mode, which
  # fortify refuses (the reMarkable SDK doesn't fortify)
  hardeningDisable = [ "fortify" ];

  # qmldiff's Cargo.lock, copied here: reading it from src would make
  # evaluating this need src, which is fetched by an aarch64 build (that a
  # PC deploying can't run). Copy it again when bumping src: the build
  # checks they match
  cargoDeps = rustPlatform.importCargoLock { lockFile = ./Cargo.lock; };
  cargoRoot = "qmldiff";
  nativeBuildInputs = [ python3 rustPlatform.cargoSetupHook cargo rustc ]
    # Cargo's build scripts run here, linked by a plain `cc` (cross-compiling,
    # the toolchain's is the target's)
    ++ lib.optional (stdenv.buildPlatform != stdenv.hostPlatform) buildPackages.stdenv.cc;

  # Its Makefile, with Qt's headers and the target as the reMarkable SDK
  # would give them
  buildPhase = ''
    runHook preBuild
    export CXX="$CXX -I${qtbase}/include -I${qtbase}/include/QtCore"
    # qmldiff's .cargo/config names Debian's cross linker for aarch64: the
    # toolchain's instead (natively, Cargo's build scripts link with it too)
    export CARGO_TARGET_${lib.toUpper (builtins.replaceStrings [ "-" ] [ "_" ] stdenv.hostPlatform.rust.rustcTarget)}_LINKER="$CC"
    make OECORE_TARGET_ARCH=aarch64 CARGO_BUILD_TARGET=${stdenv.hostPlatform.rust.rustcTarget} \
      XOVI_REPO=${xovi} SDKTARGETSYSROOT=/nonexistent
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm644 qt-resource-rebuilder.so $out/qt-resource-rebuilder.so
    runHook postInstall
  '';
  meta.license = "GPL-3.0";
}
