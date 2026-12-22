# What Vellum's packages that compile (build()) need, as Nix provides it
# (lib/vellum):
#
# - images: the container image each build() runs in (as index.json
#   records it), as an environment: reMarkable's SDKs (in /opt/codex, as
#   the image has them), tools, variables;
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

  # eeems/remarkable-toolchain's base (Eeems/images): Ubuntu with
  # build-essential, bc, curl, file, git, lzop, python3, zstd and OpenSSL's
  # headers. The build's environment always has the rest.
  toolchainBase = [ pkgs.curl pkgs.openssl.dev pkgs.openssl.out ];

  # eeems/remarkable-toolchain:<version>-aarch64: the SDKs of the three
  # arm64 tablets, side by side; build() sources the one it wants
  # (. "$(find /opt/codex/chiappa -name 'environment-setup-*' ...)")
  arm64Toolchain = version: {
    sdks = map (device: codexSdk { inherit version device; }) [ "ferrari" "chiappa" "tatsu" ];
    tools = toolchainBase;
  };

  ferrari5 = codexSdk { version = "5.8.203"; device = "ferrari"; };
in
{
  images = {
    # oxide's own (its toolchain/Containerfile): reMarkable's SDK, Zig and
    # clang-format
    "ghcr.io/eeems-org/oxide-toolchain:5.8.203-rmpp" = {
      sdks = [ ferrari5 ];
      tools = [ zig_0_17 pkgs.clang-tools ];
      env = { ZIG_TARGET = "aarch64-linux-gnu"; ENVIRONMENT_SETUP = ferrari5.setup; };
    };

    # xovi extensions (fix-ebook-links...), tun's kernel module
    "eeems/remarkable-toolchain:5.8.203-aarch64" = arm64Toolchain "5.8.203";
    "eeems/remarkable-toolchain:6.0.112-aarch64" = arm64Toolchain "6.0.112";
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
