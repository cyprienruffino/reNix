# Zig, from its official release (as oxide's image has it), for the build
# machine's CPU
# toolchainFeatures: what building it requires of the machine (lib/vellum)
{ fetchurl, stdenvNoCC, toolchainFeatures }:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "zig";
  version = "0.17.0";
  src = (fetchurl {
    url = "https://ziglang.org/download/${finalAttrs.version}/zig-${stdenvNoCC.buildPlatform.parsed.cpu.name}-linux-${finalAttrs.version}.tar.xz";
    sha256 = {
      x86_64 = "1cbe9df9f27e6b78d14ccbca43b6703a404ef79ef1c463de901d7f088d4e2026";
      aarch64 = "9e8d11661d4ae3bd57702a3832781e23ad151dde5798e16a5ccd503f65234ff8";
    }.${stdenvNoCC.buildPlatform.parsed.cpu.name};
  }).overrideAttrs { requiredSystemFeatures = toolchainFeatures; };
  requiredSystemFeatures = toolchainFeatures;
  # Static, and finds its lib/ next to itself
  dontFixup = true;
  installPhase = ''
    mkdir -p $out/share $out/bin
    cp -r . $out/share/zig
    ln -s $out/share/zig/zig $out/bin/zig
  '';
})
