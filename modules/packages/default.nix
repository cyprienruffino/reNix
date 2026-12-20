# The packages reNix builds: AppLoad apps, xovi extensions, and libraries
# they link against. Modules declare them, and read the build:
#
#   remarkable.packages.<name> = {
#     recipe = <a file or function for callPackage>;
#     src = <a source: the recipe's src argument>;  # optional
#     library = true;  # others link against it (optional)
#     deploy = true;   # a PC builds it: renix-deploy (optional)
#   };
#   config.remarkable.packages.<name>.package    # the build
#
# A recipe gets nixpkgs' packages, reNix's builders (mkAppLoadApp,
# mkXoviExtension), src, and the libraries, by name. AppLoad apps and xovi
# extensions given a src are declared here by their own modules.
#
# A package's build normally comes from reNix's binary cache, where CI puts
# reNix's packages and the apps' (nix.json), else the tablet builds it. One
# with deploy is content-addressed instead, so that renix-deploy can
# cross-compile it on a PC and publish the build as the tablet's own: for
# an app of yours that CI doesn't build, while you work on it.
{ config, lib, pkgs, renix, ... }:

let
  built = renix.lib.packagesFor pkgs config.remarkable.packages;
in
{
  options.remarkable.packages = lib.mkOption {
    description = "The packages reNix builds, by name";
    default = { };
    type = lib.types.attrsOf (lib.types.submodule ({ name, ... }: {
      options = {
        recipe = lib.mkOption {
          type = lib.types.raw;
          description = "The package's recipe: a file or a function, for callPackage";
        };
        src = lib.mkOption {
          type = lib.types.raw;
          default = null;
          description = "Its source (a flake input, a path), given to the recipe as src";
        };
        library = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Whether other packages link against it: it's in their recipes' arguments";
        };
        deploy = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Whether renix-deploy builds it on a PC: it's content-addressed then";
        };
        package = lib.mkOption {
          type = lib.types.package;
          readOnly = true;
          default = built.${name};
          defaultText = lib.literalMD "the recipe's build";
          description = "The build";
        };
      };
    }));
  };
}
