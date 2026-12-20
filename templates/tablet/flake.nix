{
  description = "My reMarkable tablets, with reNix and home-manager";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    reNix = {
      url = "github:cyprienruffino/reNix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Your apps' sources, for instance (then, in a module:
    # remarkable.appload.apps.rechords.src = inputs.rechords;):
    #   rechords = { url = "github:cyprienruffino/reChords"; flake = false; };
  };

  outputs = { nixpkgs, home-manager, reNix, ... }@inputs:
    let
      pkgs = nixpkgs.legacyPackages.aarch64-linux;

      # A tablet's configuration: reNix's modules, everything in home/, and
      # the tablet's own modules
      tablet = modules: home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        extraSpecialArgs = { inherit reNix inputs; };
        modules = [ reNix.homeModules.default ./home ] ++ modules;
      };
    in
    {
      # home-manager uses "root@<hostname>" if there is one, else "root".
      # A tablet of its own, for instance:
      #   "root@imx8mm-ferrari" = tablet [ ./hosts/ferrari ];
      homeConfigurations.root = tablet [ ];

      # The installer runs home-manager from here, at the version locked above
      packages.aarch64-linux.home-manager = home-manager.packages.aarch64-linux.default;
    };
}
