{
  description = "Nix and home-manager on the reMarkable Paper Pro family";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";

    # The tablet's own Qt version (reMarkable OS 3.29: Qt 6.10), for what must
    # match it: rcc's resources, the headers of code loaded into xochitl.
    # Follow the tablet's Qt when an OS update changes it.
    nixpkgs-qt.url = "github:nixos/nixpkgs/nixos-25.11";

    # Our apps' sources, packaged in packages/
    dice = { url = "github:cyprienruffino/remarkable-dice"; flake = false; };
    rechords = { url = "github:cyprienruffino/reChords"; flake = false; };
    # Verovio is a git submodule
    rescoreable = { url = "git+https://github.com/cyprienruffino/reScoreable?submodules=1"; flake = false; };
    recrossable = { url = "github:cyprienruffino/recrossable"; flake = false; };
    # reTerm, and the libraries it's built on (lib/default.nix)
    reterm = { url = "github:cyprienruffino/reTerm"; flake = false; };
    rmlib-paper-pro = { url = "github:cyprienruffino/rMlib-Paper-Pro"; flake = false; };

    # Vellum's package recipes (VELBUILDs), imported by lib/vellum through
    # vellum/index.json: regenerate it with vellum/import.sh when bumping this
    vellum = { url = "github:vellum-dev/vellum"; flake = false; };
  };

  outputs = { self, nixpkgs, ... }@inputs: {
    lib = import ./lib { inherit (nixpkgs) lib; inherit inputs; };

    packages = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (system:
      let pkgs = nixpkgs.legacyPackages.${system}; in
      { deploy = pkgs.callPackage ./deploy { }; }
      // nixpkgs.lib.optionalAttrs (system == "aarch64-linux") (self.lib.packagesFor pkgs));

    # Vellum's packages, built from their VELBUILDs: legacyPackages.aarch64-linux.vellum.<name>
    legacyPackages.aarch64-linux.vellum = self.lib.vellumPackagesFor nixpkgs.legacyPackages.aarch64-linux;

    # nix run github:cyprienruffino/reNix#deploy -- --host root@TABLET
    apps = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (system: {
      deploy = {
        type = "app";
        program = "${self.packages.${system}.deploy}/bin/renix-deploy";
      };
    });

    # Everything in modules/, for a tablet's home-manager configuration, and
    # the apps' own modules
    homeModules.default = {
      imports = [ ./modules "${inputs.reterm}/nix/home-manager.nix" ];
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
