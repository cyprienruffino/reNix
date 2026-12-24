{
  description = "Nix and home-manager on the reMarkable Paper Pro family";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";

    # The tablet's own Qt version (reMarkable OS 3.29: Qt 6.10), for what must
    # match it: rcc's resources, the headers of code loaded into xochitl.
    # Follow the tablet's Qt when an OS update changes it.
    nixpkgs-qt.url = "github:nixos/nixpkgs/nixos-25.11";

    # Vellum's package recipes (VELBUILDs), imported by lib/vellum through
    # vellum/index.json: regenerate it with vellum/import.sh when bumping this
    vellum = { url = "github:vellum-dev/vellum"; flake = false; };
  };

  outputs = { self, nixpkgs, ... }@inputs:
  let
    pcSystems = [ "x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin" ];
  in
  {
    lib = import ./lib { inherit (nixpkgs) lib; inherit inputs; };

    # renix-deploy, on the PCs: Linux and macOS
    packages = nixpkgs.lib.genAttrs pcSystems (system:
      let pkgs = nixpkgs.legacyPackages.${system}; in
      { deploy = pkgs.callPackage ./deploy { }; });

    # Vellum's packages, built from their VELBUILDs: legacyPackages.aarch64-linux.vellum.<name>
    legacyPackages.aarch64-linux.vellum = self.lib.vellumPackagesFor nixpkgs.legacyPackages.aarch64-linux;

    # What reNix changes in Vellum's packages, and why (vellum/fixes.nix):
    # nix eval github:cyprienruffino/reNix#vellumFixes
    vellumFixes = self.lib.vellumFixesFor nixpkgs.legacyPackages.aarch64-linux;

    # nix run github:cyprienruffino/reNix#deploy -- --host root@TABLET
    apps = nixpkgs.lib.genAttrs pcSystems (system: {
      deploy = {
        type = "app";
        program = "${self.packages.${system}.deploy}/bin/renix-deploy";
      };
    });

    # The catalogue (catalogue/), as remarkable.packages entries: reNix's CI
    # builds and caches them, and modules/ installs them
    renixPackages = import ./catalogue;

    # Everything in modules/, for a tablet's home-manager configuration
    homeModules.default = {
      imports = [ ./modules ];
      _module.args.renix = self;
    };

    templates = {
      tablet = {
        path = ./templates/tablet;
        description = "A home-manager configuration for reMarkable tablets, with reNix";
      };
      default = self.templates.tablet;
    };
  };
}
