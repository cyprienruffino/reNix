{
  description = "Nix and home-manager on the reMarkable Paper Pro family";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";

  outputs = { self, nixpkgs, ... }: {
    lib = import ./lib { inherit (nixpkgs) lib; };

    # Everything in modules/, for a tablet's home-manager configuration
    homeModules.default = ./modules;

    templates = {
      tablet = {
        path = ./templates/tablet;
        description = "A home-manager configuration for reMarkable tablets, with reNix";
      };
      default = self.templates.tablet;
    };
  };
}
