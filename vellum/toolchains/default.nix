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

  # A git checkout that a recipe's prepare() makes (prepare() doesn't run:
  # it downloads), with its submodules and Git LFS files, without .git
  gitCheckout = { hash, url, rev, dir, lfs ? false }: {
    inherit hash;
    tools = [ pkgs.git ] ++ lib.optional lfs pkgs.git-lfs;
    fetch = ''
      export HOME=$TMPDIR
      git init -q $out
      cd $out
      ${lib.optionalString lfs "git lfs install --local"}
      git remote add origin ${url}
      git fetch -q --depth 1 origin ${rev}
      git checkout -q FETCH_HEAD
      git submodule -q update --init --recursive --depth 1
      ${lib.optionalString lfs "git lfs pull"}
      find . -name .git -prune -exec rm -rf {} +
    '';
    use = fetched: ''
      cp -r ${fetched} "$srcdir"/${dir}
      chmod -R u+w "$srcdir"/${dir}
    '';
  };
  # rM2-stuff, and the archives its CMake downloads (FetchContent), which
  # its CMake files then take from the store
  rM2-stuff = hash: let
    checkout = gitCheckout {
      inherit hash;
      url = "https://github.com/timower/rM2-stuff.git";
      rev = "refs/tags/v0.1.4";
      dir = "rM2-stuff-0.1.4";
      lfs = true;
    };
    archives = {
      frida = "https://github.com/frida/frida/releases/download/16.1.4/frida-gum-devkit-16.1.4-linux-arm64.tar.xz";
      utfcpp = "https://github.com/nemtrif/utfcpp/archive/refs/tags/v4.0.0.tar.gz";
      expected = "https://github.com/TartanLlama/expected/archive/refs/tags/v1.1.0.tar.gz";
      catch2 = "https://github.com/catchorg/Catch2/archive/refs/tags/v3.4.0.tar.gz";
    };
  in checkout // {
    tools = checkout.tools ++ [ pkgs.curl ];
    fetch = checkout.fetch + lib.concatStrings (lib.mapAttrsToList (name: url: ''
      mkdir -p downloads
      curl -Lfso downloads/${name}-${baseNameOf url} ${url}
    '') archives);
    use = fetched: checkout.use fetched + lib.concatStrings (lib.mapAttrsToList (name: url: ''
      sed -i 's|URL [^ )]*${baseNameOf url}|URL ${fetched}/downloads/${name}-${baseNameOf url}|; s|URL "''${URL}"|URL ${fetched}/downloads/frida-${baseNameOf archives.frida}|' \
        "$srcdir"/rM2-stuff-0.1.4/vendor/${name}/CMakeLists.txt
    '') archives);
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

  # Recipes whose image is here, but whose build() can't run without the
  # network: left out, with the reason
  leftOut = {
    # (netsurf and trmnl-remarkable have reNix's own recipes: vellum/recipes)
  };

  fetches = {
    # Go modules, as vendor folders
    pitwall = toltec.goVendor { hash = "sha256-1A4snaMM1yYJixp4SNGv5z6aQgXiRPE6pm+5ksD/IQc="; };
    remarkdown = toltec.goVendor { hash = "sha256-WP9AxMFNdcbaoXOZROkQ0ASDW+4c4+yrhsKO+px/pGc="; dir = "reMarkdown-0.3.0"; root = "$srcdir"; };

    # What prepare() checks out with git
    vnsee-qtfb = gitCheckout {
      hash = "sha256-EvZFdlkSC3XTCD/KJi00AuH7xHharCVkUfjOjgo5+iA=";
      url = "https://github.com/asivery/vnsee.git";
      rev = "5b220964df149943a7a2e5033feab4a1eae9321d";
      dir = "vnsee-5b220964df149943a7a2e5033feab4a1eae9321d";
    };
    yaft = rM2-stuff "sha256-j0qc8kQULLZyi8zeF/DZrR2m/DeFDiIfg9+q7/HCI3o=";
    tilem = rM2-stuff "sha256-j0qc8kQULLZyi8zeF/DZrR2m/DeFDiIfg9+q7/HCI3o=";

    # Crates, as vendor folders
    bandwhich = toltec.cargoVendor { hash = "sha256-SedQ+SrSK7tHpJeTVZO00NCv0od5qfXNRpUdp6f32vc="; };
    chessmarkable = toltec.cargoVendor { hash = "sha256-2uf71EAQ9cB/zAQvMBfZdGZ0bj5mIgZJeACHFTxKuDA="; dir = "chessmarkable-0.8.1-1"; };
    doomarkable = toltec.cargoVendor { hash = "sha256-MU8ANTkgfB+riEeAWg0ZgUa5BVtfWJ8uWKRsAIOmEc8="; };
    fourcolour = toltec.cargoVendor { hash = "sha256-y471d7IiS0NTgX52CcXZVtUlJGwWCxGmZMDRIaVmQso="; dir = "app/backend"; };
    retaskable = toltec.cargoVendor { hash = "sha256-a/QWs8YfXALo5Pkl5piKVHSRacu2xuwD2qXi1ZC5vXk="; dir = "reTaskable-1.0.5/app/backend"; };
    saver-remarkable = toltec.cargoVendor { hash = "sha256-vkeXCKZM5RsYzKhC/FDl3WKUkpG8PrE08gCiFDYvtBw="; };
    qtfblight = toltec.cargoVendor { hash = "sha256-mtZbrP7TlpfihZCtEfKPok6Vu2+ZLhAQNDXvq0NnycQ="; };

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
