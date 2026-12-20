# Experiment: a chain of content-addressed packages, rMlib-Paper-Pro and an
# app built on it (rmlib-hello), both cross-compiled and published.
#
# The native side, as a tablet evaluates it (on Nix with ca-derivations):
#   rmlib-native-ca, hello-native-ca, and placeholders: how hello's
#   derivation refers to rMlib's output, which resolving replaces
# The PC's side: rmlib-cross, and hello-cross, linked against rMlib's
#   CA path, as publish.sh recorded it in `published`
# reNix: this checkout by default; src: an rMlib-Paper-Pro checkout
{ reNix ? "git+file://${toString ../..}", src, published ? null }:
let
  inherit ((builtins.getFlake reNix).lib) cross;
  ca = drv: drv.overrideAttrs {
    __contentAddressed = true;
    outputHashMode = "recursive";
    outputHashAlgo = "sha256";
  };
  rmlibPkg = import "${src}/package.nix";
  helloPkg = import "${src}/examples/hello/package.nix";
  # A content-addressed package's published path, by its native derivation
  publishedPath = drv: builtins.storePath
    (builtins.fromJSON (builtins.readFile published)).${baseNameOf (builtins.unsafeDiscardStringContext drv.drvPath)}.out;
in
rec {
  rmlib-native-ca = ca (cross.native.callPackage rmlibPkg { });
  hello-native-ca = ca (cross.native.callPackage helloPkg { rmlib-paper-pro = rmlib-native-ca; });
  placeholders = {
    ${builtins.unsafeDiscardStringContext rmlib-native-ca.drvPath} =
      builtins.unsafeDiscardStringContext rmlib-native-ca.outPath;
  };

  rmlib-cross = cross.callPackage rmlibPkg { };
  hello-cross = cross.callPackage helloPkg { rmlib-paper-pro = publishedPath rmlib-native-ca; };
}
