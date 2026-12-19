# reCrossable: crosswords. Its build would download dlib (for the
# handwriting recognition); here dlib comes from Nix, at the same release.
{ mkAppLoadApp, src, fetchurl, ... }:

let
  # The tarball and SHA-512 of reCrossable's CMakeLists.txt
  dlib = fetchurl {
    url = "https://github.com/davisking/dlib/archive/refs/tags/v20.0.tar.gz";
    hash = "sha512-pLyy0BO9KwAAUw1oTJxLnwR/n6YhYXSzyybZb2bEowLQvRcz0Lo1Ym1XEz2RWfkBFKtRo6+PucST/z503Mc5EQ==";
  };
in
mkAppLoadApp {
  inherit src;
  preConfigure = ''
    mkdir -p "$NIX_BUILD_TOP/dlib"
    tar -xzf ${dlib} -C "$NIX_BUILD_TOP/dlib" --strip-components=1
    cmakeFlagsArray+=("-DDLIB_SOURCE_DIR=$NIX_BUILD_TOP/dlib")
  '';
}
