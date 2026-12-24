# What single Vellum packages need from reNix to build or run, one entry per
# package (by its VELBUILD's name), each saying why. Image-wide changes (a
# toolchain from nixpkgs, Nix-linked qtfb shims...) are in their images
# (vellum/toolchains). An entry has why, and some of:
#
# - upstream: where the problem is reported or fixed;
# - fetch: what the build would download, fetched beforehand into a store
#   path pinned by its hash, then put where the build looks for it
#   ({ hash, tools, fetch, use }: lib/vellum);
# - fixup: a step after each package step, in its output ($o);
# - dropDepends: dependencies that no longer hold;
# - recipe: reNix builds the package from its own recipe
#   (vellum/recipes/<name>), in place of the VELBUILD;
# - leftOut: reNix leaves the package out (the reason, in why).
#
# A switch says so for a package whose files differ from Vellum's (fixup,
# dropDepends, recipe): `nix eval github:cyprienruffino/reNix#vellumFixes`
# lists them all.
{ lib, pkgs, toltec, fetchers }:

let
  inherit (fetchers) gitCheckout rM2-stuff;

  goModules = "its Go modules, which build() downloads, pinned as a vendor folder";
  crates = "its crates, which build() downloads, pinned as a vendor folder";
  rM2 = "rM2-stuff, which prepare() checks out with git (LFS files and submodules too), and the archives its CMake downloads, pinned by hash";
in
{
  # Own recipes (vellum/recipes)
  netsurf = {
    recipe = true;
    why = "its VELBUILD installs build tools with apt-get and downloads during build(): reNix's own recipe builds the same files, with NetSurf's libraries at the commits the fork pins, and a Nix-linked qtfb shim";
  };
  trmnl-remarkable = {
    recipe = true;
    why = "its VELBUILD installs Go and Qt's tools with apt-get and downloads its Go modules during build(): reNix's own recipe builds the same files";
  };

  # Fixes to the installed files
  puzzles = {
    why = "OS 3.28 removed the font rmkit loads (NotoMono-Regular.ttf), so it doesn't start: its manifest gives nixpkgs' DejaVu Sans Mono instead, and it no longer stops at OS 3.28.0.172";
    upstream = "https://github.com/rmkit-dev/remarkable_puzzles/issues/22";
    fixup = ''
      find "$o" -name external.manifest.json -exec sed -i 's|"environment": {|"environment": {\n    "RMKIT_DEFAULT_FONT": "${pkgs.dejavu_fonts}/share/fonts/truetype/DejaVuSansMono.ttf",|' {} +
    '';
    dropDepends = [ "remarkable-os<3.28.0.172" ];
  };

  yaft = { why = rM2; fetch = rM2-stuff "sha256-j0qc8kQULLZyi8zeF/DZrR2m/DeFDiIfg9+q7/HCI3o="; };

  chessmarkable = {
    why = "its manifest has the qtfb shim treat /dev/input/touchscreen0 as no device, but on the Paper Pro Move that is the pen's device, which the shim's rM1 emulation presents as the touchscreen: it found no touchscreen and stopped at start. Its manifest no longer says so (the shim's own default leaves the real touchscreen out). And " + crates;
    fixup = ''
      find "$o" -name external.manifest.json -exec sed -i '/"QTFB_SHIM_INPUT_PATH_NULL": "\/dev\/input\/touchscreen0",/d' {} +
    '';
    fetch = toltec.cargoVendor { hash = "sha256-2uf71EAQ9cB/zAQvMBfZdGZ0bj5mIgZJeACHFTxKuDA="; dir = "chessmarkable-0.8.1-1"; };
  };

  # Downloads, pinned (the same files as Vellum's)
  pitwall = {
    why = goModules;
    fetch = toltec.goVendor { hash = "sha256-1A4snaMM1yYJixp4SNGv5z6aQgXiRPE6pm+5ksD/IQc="; };
  };
  remarkdown = {
    why = goModules;
    fetch = toltec.goVendor { hash = "sha256-WP9AxMFNdcbaoXOZROkQ0ASDW+4c4+yrhsKO+px/pGc="; dir = "reMarkdown-0.3.0"; root = "$srcdir"; };
  };

  vnsee-qtfb = {
    why = "vnsee, which prepare() checks out with git (and its submodules), pinned by hash";
    fetch = gitCheckout {
      hash = "sha256-EvZFdlkSC3XTCD/KJi00AuH7xHharCVkUfjOjgo5+iA=";
      url = "https://github.com/asivery/vnsee.git";
      rev = "5b220964df149943a7a2e5033feab4a1eae9321d";
      dir = "vnsee-5b220964df149943a7a2e5033feab4a1eae9321d";
    };
  };
  tilem = { why = rM2; fetch = rM2-stuff "sha256-j0qc8kQULLZyi8zeF/DZrR2m/DeFDiIfg9+q7/HCI3o="; };

  bandwhich = { why = crates; fetch = toltec.cargoVendor { hash = "sha256-SedQ+SrSK7tHpJeTVZO00NCv0od5qfXNRpUdp6f32vc="; }; };
  doomarkable = { why = crates; fetch = toltec.cargoVendor { hash = "sha256-MU8ANTkgfB+riEeAWg0ZgUa5BVtfWJ8uWKRsAIOmEc8="; }; };
  fourcolour = { why = crates; fetch = toltec.cargoVendor { hash = "sha256-y471d7IiS0NTgX52CcXZVtUlJGwWCxGmZMDRIaVmQso="; dir = "app/backend"; }; };
  retaskable = { why = crates; fetch = toltec.cargoVendor { hash = "sha256-a/QWs8YfXALo5Pkl5piKVHSRacu2xuwD2qXi1ZC5vXk="; dir = "reTaskable-1.0.5/app/backend"; }; };
  saver-remarkable = { why = crates; fetch = toltec.cargoVendor { hash = "sha256-vkeXCKZM5RsYzKhC/FDl3WKUkpG8PrE08gCiFDYvtBw="; }; };

  # Left out
  oxide = {
    leftOut = true;
    why = "reNix doesn't support Oxide: it replaces reMarkable's interface, and its launcherctl conflicts with tripletap";
  };
  qtfblight = {
    leftOut = true;
    why = "it needs Oxide's display server (oxide-display), which reNix doesn't support";
  };

}
