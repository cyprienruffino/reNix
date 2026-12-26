# reNix's catalogue: what reNix itself is built on (xovi and its scripts,
# AppLoad and its shims, qt-resource-rebuilder), built from upstream
# sources, and what reNix's modules install: the rmfakecloud installer
# (modules/rmfakecloud), locale-settings (modules/locale-settings) and
# remarkable-sync-anything (modules/sync-anything), as remarkable.packages
# entries. Everything else comes from
# Vellum's recipes (modules/vellum). reNix's CI builds and caches them
# (renixPackages in flake.nix).
{
  xovi.recipe = ./xovi/package.nix;
  xovi-scripts.recipe = ./xovi-scripts/package.nix;
  appload.recipe = ./appload/package.nix;
  qtfb-shim.recipe = ./qtfb-shim/package.nix;
  qt-resource-rebuilder.recipe = ./qt-resource-rebuilder/package.nix;
  rmfakecloud-installer.recipe = ./rmfakecloud-installer/package.nix;
  locale-settings.recipe = ./locale-settings/package.nix;
  remarkable-sync-anything.recipe = ./remarkable-sync-anything/package.nix;
}
