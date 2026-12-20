# A content-addressed copy of a store path under a given name: Nix itself
# then computes the path's CA path, self-references included.
#
# path: the store path (built already); or drv: a derivation, built first
{ path ? null, drv ? null, name, nixpkgs }:
let
  pkgs = import nixpkgs { system = builtins.currentSystem; };
  src = if drv != null then drv else builtins.storePath path;
in
derivation {
  inherit name;
  system = builtins.currentSystem;
  builder = "${pkgs.bash}/bin/bash";
  PATH = pkgs.lib.makeBinPath [ pkgs.coreutils pkgs.findutils pkgs.perl ];
  args = [ "-ec" ''
    cp -a ${src} $out
    chmod -R u+w $out
    # (read here: a derivation's path may only be known once it's built)
    old=$(basename ${src} | cut -c1-32)
    new=$(basename $out | cut -c1-32)
    # The source's own path, in files and symlinks, becomes this output's
    find $out -type f -exec perl -0777 -pi -e "s/$old/$new/g" {} +
    find $out -type l | while read -r l; do
      t=$(readlink "$l"); case $t in *$old*) ln -sfn "''${t//$old/$new}" "$l" ;; esac
    done
  '' ];
  __contentAddressed = true;
  outputHashMode = "recursive";
  outputHashAlgo = "sha256";
}
