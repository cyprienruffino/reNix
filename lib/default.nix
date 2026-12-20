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

  # A package's build with pkgs: its recipe, called with pkgs, reNix's
  # builders, its src, and the libraries
  build = { pkgs, qtPkgs, libraries }: entry:
    let
      scope = pkgs // libraries // {
        mkAppLoadApp = import ./appload-app.nix { inherit lib pkgs qtPkgs; };
        mkXoviExtension = import ./xovi-extension.nix { inherit lib qtPkgs; };
        src = entry.src or null;
        callPackage = lib.callPackageWith scope;
      };
    in
    scope.callPackage entry.recipe { };

  isLibrary = entry: entry.library or false;

  # As the tablet builds them, all content-addressed
  packagesFor = pkgs: entries:
    let
      qtPkgs = inputs.nixpkgs-qt.legacyPackages.${pkgs.stdenv.hostPlatform.system};
      built = libraries: entry: contentAddressed (build { inherit pkgs qtPkgs libraries; } entry);
      libraries = lib.mapAttrs (_: built { }) (lib.filterAttrs (_: isLibrary) entries);
    in
    lib.mapAttrs (name: entry: libraries.${name} or (built libraries entry)) entries;

  # Cross-compiled, under the names of their native builds. A package links
  # against each library's published path (published.<name>, from the
  # deploy): the path its native build links against on the tablet. The
  # libraries themselves are cross-compiled.
  crossPackagesWith = { entries, native, published ? { } }:
    let
      asNative = name: drv: lib.overrideDerivation drv (_: { inherit (native.${name}) name; });
      built = libraries: name: entry: asNative name (build {
        inherit (cross) pkgs;
        qtPkgs = crossQt.pkgs;
        inherit libraries;
      } entry);
      libraries = lib.mapAttrs (built { }) (lib.filterAttrs (_: isLibrary) entries);
      # (a published path, or a derivation that gives it)
      linked = lib.mapAttrs (name: drv:
        if !(published ? ${name}) then drv
        else if lib.isDerivation published.${name} then published.${name}
        else builtins.storePath published.${name}) libraries;
    in
    lib.mapAttrs (name: entry: libraries.${name} or (built linked name entry)) entries;
in
{
  # importDir { dir; except ? [ ]; }: every module in dir, for `imports`
  importDir = import ./import-dir.nix { inherit lib; };

  # packagesFor pkgs entries: packages, by name, built with pkgs,
  # content-addressed: a PC publishes its cross builds as their outputs
  # (crossPackagesWith, deploy/), and a tablet builds them itself only
  # without one. entries: as remarkable.packages (modules/packages), whose
  # builds these are: { recipe; src ? null; library ? false; }.
  inherit packagesFor;

  # crossPackagesWith { entries; native; published ? { }; }: those packages,
  # cross-compiled on an x86_64 PC (lib/cross.nix), each byte-identical to
  # its native build (native.<name>) and under its name. Packages link
  # against the libraries' published paths (published.<name>: a path, or a
  # derivation giving it), which renix-deploy publishes first.
  inherit crossPackagesWith isLibrary;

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
