# What renix-deploy needs from a tablet's config: its home-manager
# generation, and the packages it has a PC build (remarkable.packages,
# deploy = true),
# with the reNix the config itself uses (its input `reNix`):
#   native.<name>: as the tablet builds it (content-addressed)
#   cross.<name>: the PC's cross build of it, linked against the libraries'
#     published paths
#
# published: renix-deploy's record of what it published, a JSON file
# {<native derivation>: {out: <path>}}
{ config, name, published ? null }:

let
  flake = builtins.getFlake config;
  home = flake.homeConfigurations.${name};
  reNix = flake.inputs.reNix or (throw "${config}: renix-deploy needs reNix as the input `reNix`");
  entries = home.config.remarkable.packages;
  native = builtins.mapAttrs (_: entry: entry.package) entries;
  libraries = builtins.filter (n: reNix.lib.isLibrary entries.${n} && reNix.lib.isDeployed entries.${n})
    (builtins.attrNames entries);

  record = if published == null then { } else builtins.fromJSON (builtins.readFile published);
  key = drv: baseNameOf (builtins.unsafeDiscardStringContext drv.drvPath);
  publishedLibraries = builtins.listToAttrs (builtins.concatMap
    (lib: let k = key native.${lib}; in
      if record ? ${k} then [ { name = lib; value = record.${k}.out; } ] else [ ])
    libraries);
  cross = reNix.lib.crossPackagesWith { inherit entries native; published = publishedLibraries; };
in
{
  inherit (home) activationPackage;
  inherit native cross;

  # For renix-deploy: the derivations and names, and the nixpkgs copy.nix's
  # tools come from
  plan = {
    generation = home.activationPackage.drvPath;
    nixpkgs = reNix.inputs.nixpkgs.outPath;
    packages = builtins.mapAttrs (n: drv: {
      inherit (native.${n}) name drvPath;
      cross = drv.drvPath;
    }) cross;
  };
}
