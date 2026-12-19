{
  # Experiment: native CA build versus a CA copy of the PC's cross build
  inputs.reNix.url = "path:/home/root/ca-exp/reNix";
  outputs = { reNix, ... }:
    let
      pkgs = reNix.inputs.nixpkgs.legacyPackages.aarch64-linux;
      native = reNix.packages.aarch64-linux.rechords;
      ca = drv: drv.overrideAttrs { __contentAddressed = true; outputHashMode = "recursive"; outputHashAlgo = "sha256"; };
      cross = builtins.storePath "/nix/store/8wjvarqc1sp9pz1aqvhskgh62ikcqbh7-rechords-unstable-20261219120903";
    in {
      native-ca = ca native;
      cross-copy-ca = ca (pkgs.runCommand native.name { } "cp -r ${cross}/. $out");
    };
}
