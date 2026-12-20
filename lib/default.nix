# reNix's library, as reNix.lib
{ lib, inputs }:

let
  cross = import ./cross.nix { inherit lib; inherit (inputs) nixpkgs; };
  crossQt = import ./cross.nix { inherit lib; nixpkgs = inputs.nixpkgs-qt; };

  contentAddressed = drv: drv.overrideAttrs {
    __contentAddressed = true;
    outputHashMode = "recursive";
    outputHashAlgo = "sha256";
  };

  # reNix's libraries, which packages link against, by name: for callPackage
  libraryFiles = {
    rmlib-paper-pro = "${inputs.rmlib-paper-pro}/package.nix";
    ghostty-vt = "${inputs.reterm}/nix/ghostty-vt.nix";
  };

  # As the tablet builds them, all content-addressed
  packagesFor =
    pkgs:
    let
      libraries = lib.mapAttrs (_: f: contentAddressed (pkgs.callPackage f { })) libraryFiles;
    in
    lib.mapAttrs (_: contentAddressed) (import ../packages { inherit lib pkgs inputs libraries; })
    // libraries;

  # Cross-compiled, under the names of their native builds. A package links
  # against each library's published path (published.<name>, from the
  # deploy): the path its native build links against on the tablet. The
  # libraries themselves are cross-compiled.
  nativePackages = packagesFor cross.native;
  asNative = name: drv: lib.overrideDerivation drv (_: { inherit (nativePackages.${name}) name; });
  crossPackagesWith =
    published:
    let
      libraries = lib.mapAttrs (name: f: asNative name (cross.callPackage f { })) libraryFiles;
      # (a published path, or a derivation that gives it)
      linked = lib.mapAttrs (name: drv:
        if !(published ? ${name}) then drv
        else if lib.isDerivation published.${name} then published.${name}
        else builtins.storePath published.${name}) libraries;
    in
    lib.mapAttrs asNative (import ../packages {
      inherit lib inputs;
      inherit (cross) pkgs;
      qtPkgs = crossQt.pkgs;
      libraries = linked;
    })
    // libraries;
in
{
  # importDir { dir; except ? [ ]; }: every module in dir, for `imports`
  importDir = import ./import-dir.nix { inherit lib; };

  # packagesFor pkgs: reNix's packages (packages/) and libraries, built with
  # pkgs, content-addressed: a PC publishes its cross builds as their outputs
  # (crossPackagesWith, deploy/), and a tablet builds them itself only
  # without one.
  inherit packagesFor;

  # crossPackagesWith published: those packages and libraries, cross-compiled
  # on an x86_64 PC (lib/cross.nix), each byte-identical to its native build
  # and under its name. Packages link against the libraries' published paths
  # (published.<name>: a path, or a derivation giving it), which renix-deploy
  # publishes first.
  inherit crossPackagesWith;

  # The libraries' names
  libraries = builtins.attrNames libraryFiles;

  inherit contentAddressed;

  # cross.callPackage f args: f built for the tablets on an x86_64 PC,
  # byte-identical to its native build (lib/cross.nix); crossQt, the same
  # for nixpkgs-qt
  inherit cross crossQt;

  # vellumPackagesFor pkgs: Vellum's packages and subpackages, by name,
  # built from their VELBUILDs (lib/vellum)
  vellumPackagesFor = pkgs: import ./vellum {
    inherit lib pkgs;
    inherit (inputs) vellum;
    index = lib.importJSON ../vellum/index.json;
  };
}
