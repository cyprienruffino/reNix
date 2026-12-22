# NetSurf for the reMarkable (github.com/MaicroNotHard/netsurf-reMarkable),
# an AppLoad app drawing through qtfb. Vellum's VELBUILD installs build tools
# with apt-get, and its scripts download and build the image libraries and
# clone NetSurf's: here, the libraries are nixpkgs' (from cache.nixos.org),
# but for libcss, newer, and the fork's libnsfb, with the fork's browser.
# The same files as Vellum's package, but for the qtfb shim the manifest
# preloads (Nix-linked, as the browser is); Choices, external.manifest.json
# and icon.png are Vellum's (MIT).
{ lib, pkgs, target, qtPkgs, mkRecipe }:

let
  version = "0.5.0";
  commit = "125e7e10d044e6eef1fa391a979067fb1c18cb3c";

  # What isn't nixpkgs': the fork's libnsfb (its reMarkable surface: screen,
  # pen and touch input), and the NetSurf libraries the browser needs newer
  # than nixpkgs' releases, at the commits scripts/versions.sh pins
  pins = {
    # CSS_UNIT_CALC...
    libcss = { rev = "104d87fde48b9e022cd3cdad28aeb4d8cc0a0c5a"; hash = "sha256-/qT/cK0o5Be2aUeXBZulgmCoSuj8sc4JhTBKQNJifh0="; };
    libnsfb = { owner = "MaicroNotHard"; repo = "libnsfb-reMarkable"; rev = "276bedfc7108f8ce2e596454688cead253fc783d"; hash = "sha256-EaqmGIpegd7vyZxHtyxOSTj0S6cmhZHtEQirChozemQ="; };
  };
  fetch = name: pin: pkgs.fetchFromGitHub {
    owner = pin.owner or "netsurf-browser";
    repo = pin.repo or name;
    inherit (pin) rev hash;
  };

  # NetSurf's libraries, nixpkgs' (from cache.nixos.org, as CI builds
  # natively), with the fork's libnsfb. Cross-compiling from an x86_64 PC
  # (local tests), NetSurf's buildsystem needs BUILD_CC (cc) for the build
  # machine, and nixpkgs' pkg-config by the target's name.
  netsurfLibraries = [ "netsurf-buildsystem" "libcss" "libdom" "libhubbub" "libnsbmp" "libnsfb" "libnsgif" "libnslog" "libnspsl" "libnsutils" "libparserutils" "libsvgtiny" "libutf8proc" "libwapcaplet" "nsgenbind" ];
  cross = !pkgs.stdenv.buildPlatform.isAarch64;
  ns = target.appendOverlays ([
    (final: prev: lib.mapAttrs (name: pin: prev.${name}.overrideAttrs (old: {
      version = "0-unstable-${builtins.substring 0 7 pin.rev}";
      src = fetch name pin;
      # (fixes for the releases, in these commits)
      patches = [ ];
      # What release tarballs come with already generated
      nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ (with final.buildPackages; [ perl python3 flex bison gperf ]);
    })) pins)
    (final: prev: {
      libnsfb = prev.libnsfb.overrideAttrs (old: {
        # Its reMarkable surface only (no SDL)
        buildInputs = [ final.netsurf-buildsystem final.libevdev final.systemdLibs ];
        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ final.buildPackages.pkg-config ];
      });
    })
  ] ++ lib.optional cross (final: prev: lib.genAttrs netsurfLibraries (name: prev.${name}.overrideAttrs (old: {
    depsBuildBuild = (old.depsBuildBuild or [ ]) ++ [ final.buildPackages.stdenv.cc ];
    # (their generators, which nixpkgs lists as the target's)
    nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ (with final.buildPackages; [ perl python3 flex bison gperf ]);
    makeFlags = (old.makeFlags or [ ]) ++ [ "BUILD_CC=cc" ];
    preBuild = (old.preBuild or "") + pkgConfig;
  }))));

  pkgConfig = ''
    makeFlagsArray+=("PKGCONFIG=$PKG_CONFIG" "PKG_CONFIG=$PKG_CONFIG")
  '';

  browser = ns.stdenv.mkDerivation {
    pname = "netsurf-remarkable-nsfb";
    inherit version;
    src = pkgs.fetchFromGitHub {
      owner = "MaicroNotHard";
      repo = "netsurf";
      rev = "d22715476316ef2f93b31cd7160641ed6772bb8d";
      hash = "sha256-xaHxe996i33m0BTTLt1fr4dZ12n4NVy7IaRkPYwnJTE=";
    };
    # With the libraries of its build tools (tools/: convert_image...)
    depsBuildBuild = with ns.buildPackages; [ stdenv.cc libpng zlib ];
    nativeBuildInputs = with ns.buildPackages; [ pkg-config perl perlPackages.HTMLParser xxd flex bison gperf nsgenbind ];
    buildInputs = with ns; [
      curl openssl libjpeg libpng libwebp libjxl expat freetype libevdev systemdLibs libuuid
      libcss libdom libhubbub libnsbmp libnsfb libnsgif libnslog libnspsl libnsutils libparserutils libsvgtiny libutf8proc libwapcaplet
    ];
    # (and libutf8proc's header in its own folder, as build.sh adds)
    env.NIX_CFLAGS_COMPILE = "-fcommon -I${ns.libutf8proc}/include/libutf8proc";
    # libnsfb's reMarkable surface and the frontend's import use them;
    # their pkg-config files say not
    env.NIX_LDFLAGS = "-levdev -ludev -luuid";
    makeFlags = [
      "BUILD_CC=cc"
      "TARGET=framebuffer"
      "NETSURF_FB_FONTLIB=freetype"
      # glibc's iconv (the fork's scripts build GNU libiconv for toltec's)
      "NETSURF_USE_LIBICONV_PLUG=YES"
      "NETSURF_USE_DUKTAPE=NO"
      "NETSURF_REMARKABLE=YES"
      "NETSURF_STRIP_BINARY=NO"
    ];
    preBuild = pkgConfig;
    installPhase = ''
      runHook preInstall
      install -Dm755 nsfb $out/bin/nsfb
      mkdir -p $out/res
      cp -L frontends/framebuffer/res/{adblock.css,default.css,quirks.css,internal.css,Messages,credits.html,licence.html,welcome.html,welcome-netsurf.html,netsurf.png} $out/res/
      runHook postInstall
    '';
  };

  # The packaging repository: its licence
  packaging = pkgs.fetchFromGitHub {
    owner = "MaicroNotHard";
    repo = "netsurf-reMarkable";
    rev = commit;
    hash = "sha256-Fr8KoxpXZVi1ER4AmJg4+nxbCG3kVwpKAHuCKkvSw9U=";
  };

  # AppLoad's qtfb shim, which the manifest preloads, built against the same
  # libraries as the browser: reNix's (~/shims) is built for the tablet's
  # own, which Nix's loader doesn't search
  shim = ns.stdenv.mkDerivation {
    pname = "qtfb-shim-nix";
    version = "0.6.0";
    src = pkgs.callPackage ../../../catalogue/appload/source.nix { };
    nativeBuildInputs = [ ns.buildPackages.cmake ];
    cmakeDir = "../shim";
    installPhase = ''
      runHook preInstall
      install -Dm755 qtfb-shim.so $out/lib/qtfb-shim.so
      runHook postInstall
    '';
  };

  dejavu = pkgs.fetchurl {
    url = "https://downloads.sourceforge.net/project/dejavu/dejavu/2.37/dejavu-fonts-ttf-2.37.tar.bz2";
    sha512 = "bafa39321021097432777f0825d700190c23f917d754a4504722cd8946716c22c083836294dab7f3ae7cf20af63c4d0944f3423bf4aa25dbca562d1f30e00654";
  };
  notoCjk = pkgs.fetchurl {
    url = "https://github.com/notofonts/noto-cjk/releases/download/Sans2.004/08_NotoSansCJKsc.zip";
    sha512 = "d523187e27fa554d9ae3c64496235f0bd3a505a8f31f89da2762df5148be83ba1c2650fe6fa125b0214e2c1c699ee22703371b81a4d3141e522149915121fdf4";
  };
in
mkRecipe {
  pname = "netsurf";
  inherit version;
  description = "Lightweight web browser";
  homepage = "https://github.com/MaicroNotHard/netsurf-reMarkable";
  license = lib.licenses.gpl2Only;
  depends = [ "appload" ];

  dontUnpack = true;
  nativeBuildInputs = [ pkgs.unzip pkgs.jq ];
  installPhase = ''
    runHook preInstall
    app=$out/home/root/xovi/exthome/appload/netsurf
    install -Dm755 ${browser}/bin/nsfb $app/netsurf
    jq --arg shim ${shim}/lib/qtfb-shim.so '.environment.LD_PRELOAD = $shim' ${./external.manifest.json} > manifest.json
    install -Dm644 manifest.json $app/external.manifest.json
    install -Dm644 -t $app/res ${browser}/res/*
    install -Dm644 ${./Choices} $app/res/Choices
    install -Dm644 ${./icon.png} $app/icon.png
    install -Dm644 ${packaging}/LICENSE $out/home/root/.vellum/licenses/netsurf/LICENSE

    tar -xjf ${dejavu}
    install -Dm644 -t $app/res/fonts dejavu-fonts-ttf-2.37/ttf/{DejaVuSans,DejaVuSans-Bold,DejaVuSans-Oblique,DejaVuSans-BoldOblique,DejaVuSerif-Bold,DejaVuSerif-Italic,DejaVuSansMono,DejaVuSansMono-Bold}.ttf
    unzip -q ${notoCjk} NotoSansCJKsc-Regular.otf
    install -Dm644 -t $app/res/fonts NotoSansCJKsc-Regular.otf
    runHook postInstall
  '';
}
