# toltec's build images (github.com/toltec-dev/toolchain, v4.0), made from
# nixpkgs. toltec builds its own GCC (crosstool-ng) and the libraries of its
# base image for an old glibc, so that binaries run on the reMarkable 1 and 2
# too; here they're nixpkgs', for aarch64: the binaries run on Nix's glibc and
# libraries, from the store, like every other nixpkgs program on the tablet.
#
# What recipes rely on is kept: /opt/x-tools/switch-aarch64.sh sets the same
# variables (CROSS_COMPILE, CHOST, SYSROOT, PKG_CONFIG_LIBDIR...), and the
# compiler goes by toltec's names (aarch64-remarkable-linux-gnu-gcc...).
{ lib, pkgs, qtPkgs }:

let
  # The tablet's side: natively on an arm64 builder (reNix's CI), cross from
  # an x86_64 PC (local tests)
  target = if pkgs.stdenv.buildPlatform.isAarch64 then pkgs else pkgs.pkgsCross.aarch64-multiplatform;
  inherit (target.stdenv) cc;
  chost = "aarch64-remarkable-linux-gnu";
  xtools = "/opt/x-tools/${chost}";

  # The base image's sysroot libraries, as nixpkgs has them
  libraries = with target; [ libcap util-linux systemdLibs zlib libpng libevdev openssl curl ];
  dev = map lib.getDev libraries;

  # The compiler and binutils, under toltec's names
  bin = pkgs.runCommand "toltec-x-tools" { } ''
    mkdir -p $out/bin
    for tool in cc gcc g++ c++ cpp ld ar as nm objcopy objdump ranlib readelf strip strings size addr2line c++filt; do
      for dir in ${cc}/bin ${cc.bintools}/bin; do
        if [ -e "$dir/${cc.targetPrefix}$tool" ]; then
          ln -s "$dir/${cc.targetPrefix}$tool" "$out/bin/${chost}-$tool"
          break
        fi
      done
    done
    ln -s ${pkgs.buildPackages.pkg-config}/bin/pkg-config $out/bin/${chost}-pkg-config
  '';

  # Headers and pkg-config files where SYSROOT says, for recipes that look
  sysroot = pkgs.symlinkJoin { name = "toltec-sysroot"; paths = dev; postBuild = "mkdir -p $out/usr && ln -s ../include $out/usr/include && ln -s ../lib $out/usr/lib"; };

  # toltec's switch script, plus the libraries for nixpkgs' compiler wrapper
  # (which also sets their RUNPATH)
  switch = extra: pkgs.writeText "switch-aarch64.sh" (''
    export ARCH=aarch64
    export CHOST=${chost}
    export CROSS_COMPILE=${chost}-
    export PATH="$PATH:${xtools}/bin"
    export PKG_CONFIG_LIBDIR=${lib.concatMapStringsSep ":" (d: "${d}/lib/pkgconfig:${d}/share/pkgconfig") dev}
    export SYSROOT=${xtools}/${chost}/sysroot
    export NGCONFIG=${chost}
    export TARGET_PREFIX=${chost}
    export NIX_CFLAGS_COMPILE_${cc.suffixSalt}="''${NIX_CFLAGS_COMPILE_${cc.suffixSalt}:-} ${lib.concatMapStringsSep " " (d: "-isystem ${d}/include") dev}"
    export NIX_LDFLAGS_${cc.suffixSalt}="''${NIX_LDFLAGS_${cc.suffixSalt}:-} ${lib.concatMapStringsSep " " (l: "-L${lib.getLib l}/lib") libraries}"
  '' + extra);

  # What recipes install with apt-get (Debian's package names) that an image
  # has: an apt-get that installs nothing, and fails for anything else
  aptGet = provides: pkgs.writeShellScript "apt-get" ''
    case "$1" in
      update) exit 0 ;;
      install) shift ;;
      *) echo "apt-get $1: not in a reNix build" >&2; exit 1 ;;
    esac
    for p; do
      case "$p" in
        -*${lib.concatMapStrings (p: " | ${p}") provides}) ;;
        *) echo "apt-get: $p isn't in this image (reNix: vellum/toolchains/toltec.nix)" >&2; exit 1 ;;
      esac
    done
  '';

  # Qt's build tools where Debian's qt6-base-dev has them: the tablet's Qt
  # version (rcc's resources), as reNix's apps use
  qtTools = qtPkgs.buildPackages.qt6.qtbase;

  image = { extra ? "", tools ? [ ], env ? { }, apt ? { } }: {
    sdks = [ ];
    tools = [ bin ] ++ tools;
    binds = {
      "/opt/x-tools/switch-aarch64.sh" = switch extra;
      "${xtools}/bin" = "${bin}/bin";
      "${xtools}/${chost}/sysroot" = sysroot;
      "/usr/local/bin/apt-get" = aptGet (lib.attrNames apt);
    } // lib.foldl' (a: b: a // b) { } (lib.attrValues apt);
    # Build tools: no package may refer to them
    buildOnly = [ bin sysroot cc cc.cc cc.bintools (lib.getDev cc.libc) target.linuxHeaders ] ++ dev ++ tools
      ++ lib.optional (apt ? qt6-base-dev) qtTools;
    inherit env;
    # After each package step: the manifests preload the shims above
    fixup = ''
      find "$o" -name '*manifest.json' -exec sed -i 's|/home/root/shims/qtfb-shim|${qtfbShims}/lib/qtfb-shim|' {} +
    '';
  };

  go = pkgs.buildPackages.go;
  # Rust for the tablet's side: on an x86_64 PC, the cross rustc, with the
  # target's standard library
  inherit (target.buildPackages) rustc cargo;

  # AppLoad's qtfb shims, which apps' manifests preload, against nixpkgs'
  # libraries as the apps are: the tablet's (~/shims) are built for its own,
  # which Nix's loader doesn't search
  qtfbShims = target.stdenv.mkDerivation {
    pname = "qtfb-shims-nix";
    version = "0.6.0";
    src = pkgs.callPackage ../../catalogue/appload/source.nix { };
    nativeBuildInputs = [ target.buildPackages.cmake ];
    cmakeDir = "../shim";
    installPhase = ''
      runHook preInstall
      install -Dm755 qtfb-shim.so qtfb-shim-32bit.so -t $out/lib
      runHook postInstall
    '';
  };

  okp = ps: ps.buildPythonPackage rec {
    pname = "okp";
    version = "0.0.54";
    src = ps.fetchPypi { inherit pname version; hash = "sha256-6ko8swMI7oEMxi5LteVwORYz1nxwQkh0CxTs381POwM="; };
    pyproject = true;
    build-system = [ ps.setuptools ];
    dependencies = [ ps.future ];
  };
in
{
  inherit aptGet;
  base = image { };
  golang = image {
    extra = "export GOARCH=arm64\n";
    tools = [ go ];
    # nixpkgs' Go, never another one downloaded for a go.mod
    env.GOTOOLCHAIN = "local";
  };

  # nixpkgs' stable Rust, in place of toltec's nightly (no recipe needs it)
  rust = image {
    extra = "export CARGO_BUILD_TARGET=aarch64-unknown-linux-gnu\n";
    tools = [ rustc cargo ];
    # (for rcc)
    apt.qt6-base-dev."/usr/lib/qt6/libexec" = "${qtTools}/libexec";
    # toltec's cargo config: the target's linker
    env = {
      CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER = "${chost}-gcc";
      CARGO_NET_OFFLINE = "true";
      # C compiled by crates' build scripts (the cc crate), as toltec's
      # older GCC takes it: nixpkgs' defaults to C23 (bool keywords), and
      # makes errors of what were warnings (implicit declarations...)
      # (by the target's name: TARGET_CFLAGS only applies to cross builds)
      CFLAGS_aarch64_unknown_linux_gnu = "-std=gnu17 -fpermissive";
    };
  };

  # Python and pip, with what recipes pip-install already there (pip then
  # has nothing to download): okp, rmkit's transpiler
  python = image {
    # (3.12: okp needs future, which nixpkgs has up to it)
    tools = [ (pkgs.buildPackages.python312.withPackages (ps: [ ps.pip (okp ps) ])) ];
  };

  # A package's crates (from its Cargo.lock), fetched as a vendor folder
  # (cargo vendor), from the folder it builds in; its build reads them
  # through CARGO_HOME's config, as cargo vendor says
  cargoVendor = { hash, dir ? "." }: {
    inherit hash;
    tools = [ cargo ];
    fetch = ''
      cd ${dir}
      export CARGO_HOME=$TMPDIR/cargo-home
      cargo vendor --locked --versioned-dirs $out/vendor > config.toml
      # (the vendor folder by a placeholder: no reference to itself)
      sed "s|$out/vendor|@vendor@|" config.toml > $out/config.toml
    '';
    use = fetched: ''
      export CARGO_HOME=$HOME/.cargo
      mkdir -p $CARGO_HOME/registry/src/vendored
      sed "s|@vendor@|${fetched}/vendor|" ${fetched}/config.toml > $CARGO_HOME/config.toml
      # The crates also where a download would put them, for recipes that
      # take files from there (licences)
      for crate in ${fetched}/vendor/*; do ln -s $crate $CARGO_HOME/registry/src/vendored/; done
      # The crates' paths in the binary (panic messages): not the download's
      export RUSTFLAGS="''${RUSTFLAGS:-} --remap-path-prefix=${fetched}/vendor=/cargo/vendor"
    '';
  };

  # A package's Go modules, fetched as its vendor folder (go mod vendor),
  # from the folder it builds in
  # (root: where the build finds dir, when the sources aren't in $builddir)
  goVendor = { hash, dir ? ".", root ? "$builddir" }: {
    inherit hash;
    tools = [ go ];
    fetch = ''
      cd ${dir}
      export GOTOOLCHAIN=local HOME=$TMPDIR GOPATH=$TMPDIR/go GOFLAGS=-modcacherw
      go mod vendor -o $out
    '';
    use = fetched: ''
      cp -r ${fetched} "${root}"/${dir}/vendor
      chmod -R u+w "${root}"/${dir}/vendor
    '';
  };
}
