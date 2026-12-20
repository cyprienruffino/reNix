# A content-addressed copy of a store path under a given name: Nix itself
# then computes the path's CA path, self-references included.
{ path, name, nixpkgs }:
let
  pkgs = import nixpkgs { system = builtins.currentSystem; };
  src = builtins.storePath path;
  old = builtins.substring 11 32 src;
in
derivation {
  inherit name;
  system = builtins.currentSystem;
  builder = "${pkgs.bash}/bin/bash";
  PATH = pkgs.lib.makeBinPath [ pkgs.coreutils pkgs.findutils pkgs.perl ];
  args = [ "-ec" ''
    cp -a ${src} $out
    chmod -R u+w $out
    new=$(basename $out | cut -c1-32)
    # The source's own path, in files and symlinks, becomes this output's
    find $out -type f -exec perl -0777 -pi -e "s/${old}/$new/g" {} +
    find $out -type l | while read -r l; do
      t=$(readlink "$l"); case $t in *${old}*) ln -sfn "''${t//${old}/$new}" "$l" ;; esac
    done
  '' ];
  __contentAddressed = true;
  outputHashMode = "recursive";
  outputHashAlgo = "sha256";
}
