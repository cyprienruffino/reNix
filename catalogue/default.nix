# reNix's catalogue: the unofficial software of a reMarkable tablet (xovi,
# AppLoad, xovi extensions...), built from upstream sources, as
# remarkable.packages entries. reNix's CI builds and caches them
# (renixPackages in flake.nix).
{
  xovi.recipe = ./xovi/package.nix;
  appload.recipe = ./appload/package.nix;
  qtfb-shim.recipe = ./qtfb-shim/package.nix;
}
