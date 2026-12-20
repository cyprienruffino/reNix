# What renix-deploy needs from a tablet's config: its home-manager
# generation, and the reNix packages a PC can cross-compile, with the reNix
# the config itself uses (its input `reNix`):
#   native.<name>: as the tablet builds it (content-addressed)
#   cross.<name>: the PC's cross build of it
{ config, name }:

let
  flake = builtins.getFlake config;
  home = flake.homeConfigurations.${name};
  reNix = flake.inputs.reNix or (throw "${config}: renix-deploy needs reNix as the input `reNix`");
  native = reNix.lib.packagesFor home.pkgs;
in
{
  inherit (home) activationPackage;
  cross = reNix.lib.crossPackages;
  native = builtins.intersectAttrs reNix.lib.crossPackages native;

  # For renix-deploy: the derivations and names, and the nixpkgs copy.nix's
  # tools come from
  plan = {
    generation = home.activationPackage.drvPath;
    nixpkgs = reNix.inputs.nixpkgs.outPath;
    packages = builtins.mapAttrs (n: drv: {
      inherit (drv) name drvPath;
      cross = reNix.lib.crossPackages.${n}.drvPath;
    }) (builtins.intersectAttrs reNix.lib.crossPackages native);
  };
}
