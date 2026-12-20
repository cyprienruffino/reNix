# Cross-compiling for the tablets on an x86_64 PC, so that a package's build
# is byte-identical to its native aarch64 build (experiments/ca): the PC
# then publishes it as the native, content-addressed, derivation's output.
#
#   (import ./cross.nix { inherit lib nixpkgs; }).callPackage ./package.nix { }
#
# (reNix.lib.cross, for reNix's nixpkgs; lib.crossQt, for nixpkgs-qt)
#
# It differs from nixpkgs' own cross-compiling (pkgsCross) in what a package
# links against: the native aarch64 packages (from cache.nixos.org), not
# cross-compiled copies of them, which would be other store paths. Its build
# tools (nativeBuildInputs) still run on the PC. Each package gets both, as
# nixpkgs' splicing gives them, and mkDerivation picks one by role.
{ lib, nixpkgs }:

let
  native = nixpkgs.legacyPackages.aarch64-linux;
  crossPkgs = import nixpkgs {
    localSystem = "x86_64-linux";
    crossSystem = "aarch64-linux";
  };
  bp = crossPkgs.buildPackages; # runs on the PC, targets aarch64

  # The cross compiler, linking against the native glibc, and against gcc's
  # native runtime (libstdc++, libgcc_s) rather than its own copy of it,
  # whose path its wrapper hardcodes
  bintools = bp.wrapBintoolsWith {
    bintools = bp.binutils-unwrapped;
    libc = native.glibc;
  };
  crossRuntime = "${bp.gcc-unwrapped.lib}/aarch64-unknown-linux-gnu/lib";
  nativeRuntime = "${native.stdenv.cc.cc.lib}/lib";
  cc =
    (bp.wrapCCWith {
      cc = bp.gcc-unwrapped;
      libc = native.glibc;
      inherit bintools;
    }).overrideAttrs
      (o: {
        postFixup = (o.postFixup or "") + ''
          sed -i 's|${crossRuntime}|${nativeRuntime}|g' $out/nix-support/cc-cflags $out/nix-support/cc-ldflags
        '';
      });
  stdenv = crossPkgs.stdenv.override {
    inherit cc;
    allowedRequisites = null;
  };

  # Each native package, spliced: as a build tool, the PC's own. Functions
  # (fetchurl, runCommand...) are the PC's too, so what they make builds
  # there; package sets (qt6...) stay native, to link against.
  splice =
    name: pkg:
    if lib.isDerivation pkg then
      pkg
      // {
        __spliced = {
          buildHost = bp.${name} or pkg;
          hostTarget = pkg;
        };
      }
    else if lib.isFunction pkg then
      crossPkgs.${name} or pkg
    else
      pkg;
  pkgs = lib.mapAttrs splice native // {
    inherit stdenv;
    buildPackages = bp;
    callPackage = lib.callPackageWith pkgs;
  };
in
{
  inherit stdenv pkgs native;

  # callPackage f args: f built for the tablets on the PC, under the name of
  # its native build (nixpkgs appends the target to cross builds' names, and
  # binaries' RPATHs contain the name, which would shift their layout)
  callPackage =
    f: args:
    let
      crossBuild = lib.callPackageWith pkgs f args;
      nativeBuild = native.callPackage f args;
    in
    lib.overrideDerivation crossBuild (_: { inherit (nativeBuild) name; });
}
