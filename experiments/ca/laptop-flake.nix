{
  # Experiment: is a cross build of reChords byte-identical to its native build?
  inputs.reNix.url = "git+file:///path/to/reNix";
  outputs = { reNix, ... }:
    let
      inherit (reNix.inputs) nixpkgs nixpkgs-qt rechords;
      lib = nixpkgs.lib;
      native = nixpkgs.legacyPackages.aarch64-linux;
      cross = import nixpkgs { localSystem = "x86_64-linux"; crossSystem = "aarch64-linux"; };
      bp = cross.buildPackages; # runs on x86_64, targets aarch64

      # The cross toolchain, linking against the native aarch64 runtime
      bintools = bp.wrapBintoolsWith {
        bintools = bp.binutils-unwrapped;
        libc = native.glibc;
      };
      # gcc's runtime (libstdc++, libgcc_s): the native one, not the cross
      # toolchain's own copy, so binaries point at the same paths
      crossLib = "${bp.gcc-unwrapped.lib}/aarch64-unknown-linux-gnu/lib";
      nativeLib = "${native.stdenv.cc.cc.lib}/lib";
      cc = (bp.wrapCCWith {
        cc = bp.gcc-unwrapped;
        libc = native.glibc;
        inherit bintools;
      }).overrideAttrs (o: {
        postFixup = (o.postFixup or "") + ''
          sed -i 's|${crossLib}|${nativeLib}|g' $out/nix-support/cc-cflags $out/nix-support/cc-ldflags
        '';
      });
      stdenv = cross.stdenv.override { cc = cc; allowedRequisites = null; };
      pkgs = cross // { inherit stdenv; };

      mkAppLoadApp = import "${reNix}/lib/appload-app.nix" {
        inherit lib pkgs;
        qtPkgs = nixpkgs-qt.legacyPackages.x86_64-linux; # rcc runs on the PC
      };
      # A cross build, under the native build's name (nixpkgs appends the
      # host platform to cross builds' names, and RPATHs contain the name)
      sameName = native: drv: lib.overrideDerivation drv (_: { inherit (native) name; });

      # Qt apps link against the native aarch64 Qt, and run Qt's build tools
      # (moc, rcc) from the PC's own Qt of the same version
      x86 = nixpkgs.legacyPackages.x86_64-linux;
      mkQtApp = args: mkAppLoadApp (args // {
        cmakeFlags = (args.cmakeFlags or [ ]) ++ [ "-DQT_HOST_PATH=${x86.qt6.qtbase}" ];
      });

      ca = drv: drv.overrideAttrs { __contentAddressed = true; outputHashMode = "recursive"; outputHashAlgo = "sha256"; };
    in {
      packages.x86_64-linux = {
        rechords-cross = lib.overrideDerivation (mkAppLoadApp { src = rechords; doCheck = false; }) (_: { name = reNix.packages.aarch64-linux.rechords.name; });
        rechords-native = reNix.packages.aarch64-linux.rechords;
        rescoreable-native = reNix.packages.aarch64-linux.rescoreable;
        rescoreable-cross = sameName reNix.packages.aarch64-linux.rescoreable
          (import "${reNix}/packages/rescoreable" {
            mkAppLoadApp = mkQtApp;
            src = reNix.inputs.rescoreable;
            qt6 = native.qt6;
          });
        # Content-addressed: the output's path is the hash of its content
        rechords-native-ca = ca reNix.packages.aarch64-linux.rechords;
        rescoreable-native-ca = ca reNix.packages.aarch64-linux.rescoreable;
        rechords-cross-ca = ca (lib.overrideDerivation (mkAppLoadApp { src = rechords; doCheck = false; }) (_: { name = reNix.packages.aarch64-linux.rechords.name; }));
      };
    };
}
