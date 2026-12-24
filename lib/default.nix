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
        # nixpkgs-qt: the tablet's Qt version (moc, rcc, headers)
        inherit qtPkgs;
        mkXochitlLibrary = import ./xochitl-library.nix { inherit lib qtPkgs; };
        mkXoviExtension = import ./xovi-extension.nix { inherit lib qtPkgs; inherit (scope) mkXochitlLibrary; };
        src = entry.src or null;
        callPackage = lib.callPackageWith scope;
      };
    in
    scope.callPackage entry.recipe { };

  # The recipe of an AppLoad app or xovi extension from its source: the
  # source's package.nix, else (an app) plain mkAppLoadApp
  appRecipe = src:
    if builtins.pathExists "${src}/package.nix" then "${src}/package.nix"
    else { mkAppLoadApp, src, ... }: mkAppLoadApp { inherit src; };
  xoviRecipe = name: src:
    if builtins.pathExists "${src}/package.nix" then "${src}/package.nix"
    else throw "xovi extension ${name}: its src has no package.nix";

  isLibrary = entry: entry.library or false;
  isDeployed = entry: entry.deploy or false;

  # As the tablet builds them: content-addressed if a PC deploys them
  packagesFor = pkgs: entries:
    let
      qtPkgs = inputs.nixpkgs-qt.legacyPackages.${pkgs.stdenv.hostPlatform.system};
      built = libraries: entry:
        let drv = build { inherit pkgs qtPkgs libraries; } entry; in
        if isDeployed entry then contentAddressed drv else drv;
      libraries = lib.mapAttrs (_: built { }) (lib.filterAttrs (_: isLibrary) entries);
    in
    lib.mapAttrs (name: entry: libraries.${name} or (built libraries entry)) entries;

  # Those a PC deploys, cross-compiled, under the names of their native
  # builds. A package links against each library's published path
  # (published.<name>, from the deploy), or, for a library the PC doesn't
  # deploy, its native build (from the binary cache): the path its native
  # build links against on the tablet. Deployed libraries are themselves
  # cross-compiled.
  crossPackagesWith = { entries, native, published ? { } }:
    let
      deployed = lib.filterAttrs (_: isDeployed) entries;
      asNative = name: drv: lib.overrideDerivation drv (_: { inherit (native.${name}) name; });
      built = libraries: name: entry: asNative name (build {
        inherit (cross) pkgs;
        qtPkgs = crossQt.pkgs;
        inherit libraries;
      } entry);
      libraries = lib.mapAttrs (built { }) (lib.filterAttrs (_: isLibrary) deployed);
      # (a published path, or a derivation that gives it)
      linked = lib.mapAttrs (name: drv:
        if !(published ? ${name}) then drv
        else if lib.isDerivation published.${name} then published.${name}
        else builtins.storePath published.${name}) libraries
        // lib.mapAttrs (name: _: native.${name})
          (lib.filterAttrs (_: e: isLibrary e && !isDeployed e) entries);
    in
    lib.mapAttrs (name: entry: libraries.${name} or (built linked name entry)) deployed;
in
{
  # importDir { dir; except ? [ ]; }: every module in dir, for `imports`
  importDir = import ./import-dir.nix { inherit lib; };

  # packagesFor pkgs entries: packages, by name, built with pkgs. Those a PC
  # deploys are content-addressed: it publishes its cross builds as their
  # outputs (crossPackagesWith, deploy/), and a tablet builds them itself
  # only without one. entries: as remarkable.packages (modules/packages),
  # whose builds these are: { recipe; src ? null; library ? false;
  # deploy ? false; }.
  inherit packagesFor;

  # crossPackagesWith { entries; native; published ? { }; }: those a PC
  # deploys, cross-compiled on an x86_64 PC (lib/cross.nix), each byte-identical to
  # its native build (native.<name>) and under its name. Packages link
  # against the libraries' published paths (published.<name>: a path, or a
  # derivation giving it), which renix-deploy publishes first.
  inherit crossPackagesWith isLibrary isDeployed;

  # appRecipe src, xoviRecipe name src: an AppLoad app's or xovi extension's
  # recipe, from its source (modules/appload, modules/xovi; ci/)
  inherit appRecipe xoviRecipe;

  inherit contentAddressed;

  # build { pkgs; qtPkgs; libraries; } entry: one remarkable.packages entry,
  # built with pkgs (e.g. to try a recipe cross-compiled: cross.pkgs and
  # crossQt.pkgs)
  inherit build;

  # cross.callPackage f args: f built for the tablets on an x86_64 PC,
  # byte-identical to its native build (lib/cross.nix); crossQt, the same
  # for nixpkgs-qt
  inherit cross crossQt;

  # vellumFixesFor pkgs: what reNix changes in Vellum's packages, and why
  # (vellum/fixes.nix), by package
  vellumFixesFor = pkgs: lib.mapAttrs (_: f: {
    inherit (f) why;
    upstream = f.upstream or null;
    changes = lib.attrNames (removeAttrs f [ "why" "upstream" ]);
  }) (import ../vellum/toolchains {
    inherit lib pkgs;
    qtPkgs = inputs.nixpkgs-qt.legacyPackages.${pkgs.stdenv.hostPlatform.system};
    toolchainFeatures = [ "renix-toolchains" ];
  }).fixes;

  # vellumPackagesFor pkgs: Vellum's packages and subpackages, by name,
  # built from their VELBUILDs (lib/vellum)
  vellumPackagesFor = pkgs: import ./vellum {
    inherit lib pkgs;
    qtPkgs = inputs.nixpkgs-qt.legacyPackages.${pkgs.stdenv.hostPlatform.system};
    inherit (inputs) vellum;
    index = lib.importJSON ../vellum/index.json;
  };
}
