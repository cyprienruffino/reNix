# The toolchains Vellum's packages that compile (build()) need, as Nix
# provides them (lib/vellum builds the packages with them):
#
# - images: the container image each build() runs in (as index.json
#   records it), as an environment: reMarkable's SDKs (in /opt/codex, as
#   the image has them), tools, variables;
# - fetches: what a package's build would download (Zig packages, crates...),
#   fetched beforehand into a store path pinned by its hash, then put where
#   the build looks for it.
#
# Only what's here builds: other compiled packages are left out.
#
# toolchainFeatures: what building them requires of the machine (lib/vellum).
{ lib, pkgs, toolchainFeatures }:

let
  codexSdk = pkgs.callPackage ./codex-sdk.nix { inherit toolchainFeatures; };
  zig_0_17 = pkgs.callPackage ./zig.nix { inherit toolchainFeatures; };
  toltec = import ./toltec.nix { inherit lib pkgs; };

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

    # toltec's, from nixpkgs (toltec.nix): C and C++ apps, Go
    "ghcr.io/toltec-dev/base:v4.0" = toltec.base;
    "ghcr.io/toltec-dev/golang:v4.0" = toltec.golang;
  };

  # Recipes whose image is here, but whose build() can't run without the
  # network: left out, with the reason
  leftOut = {
    netsurf = "installs its build tools with apt-get and downloads its dependencies during build()";
    trmnl-remarkable = "installs Qt with apt-get during build()";
  };

  fetches = {
    # Go modules, as vendor folders
    pitwall = toltec.goVendor { hash = "sha256-1A4snaMM1yYJixp4SNGv5z6aQgXiRPE6pm+5ksD/IQc="; };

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
