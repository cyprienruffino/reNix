# toltec's build images (github.com/toltec-dev/toolchain, v4.0), made from
# nixpkgs. toltec builds its own GCC (crosstool-ng) and the libraries of its
# base image for an old glibc, so that binaries run on the reMarkable 1 and 2
# too; here they're nixpkgs', for aarch64: the binaries run on Nix's glibc and
# libraries, from the store, like every other nixpkgs program on the tablet.
#
# What recipes rely on is kept: /opt/x-tools/switch-aarch64.sh sets the same
# variables (CROSS_COMPILE, CHOST, SYSROOT, PKG_CONFIG_LIBDIR...), and the
# compiler goes by toltec's names (aarch64-remarkable-linux-gnu-gcc...).
{ lib, pkgs }:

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

  image = { extra ? "", tools ? [ ], env ? { } }: {
    sdks = [ ];
    tools = [ bin ] ++ tools;
    binds = {
      "/opt/x-tools/switch-aarch64.sh" = switch extra;
      "${xtools}/bin" = "${bin}/bin";
      "${xtools}/${chost}/sysroot" = sysroot;
    };
    # Build tools: no package may refer to them
    buildOnly = [ bin sysroot cc cc.cc cc.bintools (lib.getDev cc.libc) target.linuxHeaders ] ++ dev ++ tools;
    inherit env;
  };

  go = pkgs.buildPackages.go;
in
{
  base = image { };
  golang = image {
    extra = "export GOARCH=arm64\n";
    tools = [ go ];
    # nixpkgs' Go, never another one downloaded for a go.mod
    env.GOTOOLCHAIN = "local";
  };

  # A package's Go modules, fetched as its vendor folder (go mod vendor),
  # from the folder it builds in
  goVendor = { hash, dir ? "." }: {
    inherit hash;
    tools = [ go ];
    fetch = ''
      cd ${dir}
      export GOTOOLCHAIN=local HOME=$TMPDIR GOPATH=$TMPDIR/go GOFLAGS=-modcacherw
      go mod vendor -o $out
    '';
    use = fetched: ''
      cp -r ${fetched} "$builddir"/${dir}/vendor
      chmod -R u+w "$builddir"/${dir}/vendor
    '';
  };
}
