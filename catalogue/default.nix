# reNix's catalogue: the unofficial software of a reMarkable tablet (xovi,
# AppLoad, xovi extensions...), built from upstream sources, as
# remarkable.packages entries. reNix's CI builds and caches them
# (renixPackages in flake.nix).
{
  xovi.recipe = ./xovi/package.nix;
  xovi-scripts.recipe = ./xovi-scripts/package.nix;
  tripletap.recipe = ./tripletap/package.nix;
  appload.recipe = ./appload/package.nix;
  qtfb-shim.recipe = ./qtfb-shim/package.nix;
  qt-resource-rebuilder.recipe = ./qt-resource-rebuilder/package.nix;
  framebuffer-spy.recipe = ./framebuffer-spy/package.nix;
  qt-command-executor.recipe = ./qt-command-executor/package.nix;
  xovi-message-broker.recipe = ./xovi-message-broker/package.nix;
  rm-shot.recipe = ./rm-shot/package.nix;
  rm-stylus.recipe = ./rm-stylus/package.nix;
  rm-pdfium.recipe = ./rm-pdfium/package.nix;
  literm.recipe = ./literm/package.nix;
  bluetooth-settings.recipe = ./bluetooth-settings/package.nix;
  ghostbuster.recipe = ./ghostbuster/package.nix;
  quicksettings-clock-serif.recipe = ./quicksettings-clock-serif/package.nix;
}
