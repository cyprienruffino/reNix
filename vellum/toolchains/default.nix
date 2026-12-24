# The toolchains Vellum's packages that compile (build()) need, as Nix
# provides them (lib/vellum builds the packages with them):
#
# - images: the container image each build() runs in (as index.json
#   records it), as an environment: reMarkable's SDKs (in /opt/codex, as
#   the image has them), tools, variables;
# - fixes: what single packages need to build or run (vellum/fixes.nix).
#
# Only what's here builds: other compiled packages are left out.
#
# toolchainFeatures: what building them requires of the machine (lib/vellum).
{ lib, pkgs, qtPkgs, toolchainFeatures }:

let
  codexSdk = pkgs.callPackage ./codex-sdk.nix { inherit toolchainFeatures; };
  zig_0_17 = pkgs.callPackage ./zig.nix { inherit toolchainFeatures; };
  toltec = import ./toltec.nix { inherit lib pkgs qtPkgs; };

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

    # The Paper Pro's 5.6.75 SDK, which reMarkable only published for
    # x86_64 hosts: 5.8.203's, the oldest for arm64 ones (the binaries run
    # on the Pro and the Move, as 5.6.75's). What its recipes install with
    # apt-get is nixpkgs'
    "eeems/remarkable-toolchain:5.6.75-rmpp" = {
      sdks = [ ferrari5 ];
      # (and tic, which Debian images have: yaft compiles its terminfo)
      tools = toolchainBase ++ [ pkgs.buildPackages.go pkgs.buildPackages.xxd pkgs.buildPackages.ncurses ];
      binds."/usr/local/bin/apt-get" = toltec.aptGet [ "golang-go" "xxd" ];
      buildOnly = [ pkgs.buildPackages.go pkgs.buildPackages.xxd pkgs.buildPackages.ncurses ];
      # (-trimpath: no reference to Go in the binary)
      env = { GOTOOLCHAIN = "local"; GOFLAGS = "-trimpath"; };
    };

    # toltec's, from nixpkgs (toltec.nix): C and C++ apps, Go
    "ghcr.io/toltec-dev/base:v4.0" = toltec.base;
    "ghcr.io/toltec-dev/golang:v4.0" = toltec.golang;
    "ghcr.io/toltec-dev/rust:v4.0" = toltec.rust;
    "ghcr.io/toltec-dev/python:v4.0" = toltec.python;
  };

  # Each package's fixes: vellum/fixes.nix
  fixes = import ../fixes.nix {
    inherit lib pkgs toltec;
    fetchers = import ./fetchers.nix { inherit lib pkgs; };
    zig = zig_0_17;
  };
}
