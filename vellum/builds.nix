# What Vellum's packages that compile (build()) need, as Nix provides it
# (lib/vellum):
#
# - images: the container image each build() runs in (as index.json
#   records it), as an environment: reMarkable's SDK, tools, variables;
# - fetches: what a package's build would download (Zig packages, crates...),
#   fetched beforehand into a store path pinned by its hash, then put where
#   the build looks for it.
#
# Only what's here builds: other compiled packages are left out.
{ lib, pkgs, codexSdk }:

let
  # Zig, from its official release (as oxide's image has it)
  zig_0_17 = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "zig";
    version = "0.17.0";
    src = pkgs.fetchurl {
      url = "https://ziglang.org/download/${finalAttrs.version}/zig-${pkgs.stdenvNoCC.buildPlatform.parsed.cpu.name}-linux-${finalAttrs.version}.tar.xz";
      sha256 = {
        x86_64 = "1cbe9df9f27e6b78d14ccbca43b6703a404ef79ef1c463de901d7f088d4e2026";
        aarch64 = "9e8d11661d4ae3bd57702a3832781e23ad151dde5798e16a5ccd503f65234ff8";
      }.${pkgs.stdenvNoCC.buildPlatform.parsed.cpu.name};
    };
    # Static, and finds its lib/ next to itself
    dontFixup = true;
    installPhase = ''
      mkdir -p $out/share $out/bin
      cp -r . $out/share/zig
      ln -s $out/share/zig/zig $out/bin/zig
    '';
  });
in
{
  images = {
    # oxide's own (its toolchain/Containerfile): reMarkable's SDK, Zig and
    # clang-format
    "ghcr.io/eeems-org/oxide-toolchain:5.8.203-rmpp" = {
      sdk = codexSdk { version = "5.8.203"; device = "ferrari"; };
      tools = [ zig_0_17 pkgs.clang-tools ];
      env.ZIG_TARGET = "aarch64-linux-gnu";
    };
  };

  fetches = {
    # libghostty-vt's Zig packages, into Zig's package cache
    oxide = {
      hash = "sha256-FPOkuXek06a1q04ojk7gsXe4eOV9e+oWQ5RfbS/Cvtk=";
      tools = [ zig_0_17 ];
      fetch = ''
        cd shared/libghostty-vt/src
        export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-cache
        zig build --fetch=all
        mkdir -p $out
        cp -r $ZIG_GLOBAL_CACHE_DIR/p $out/p
      '';
      use = fetched: ''
        export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-cache
        mkdir -p $ZIG_GLOBAL_CACHE_DIR
        ln -s ${fetched}/p $ZIG_GLOBAL_CACHE_DIR/p
      '';
    };
  };
}
