# importDir { dir; except ? [ ]; } — every module in `dir`, for use as an
# `imports` list: subdirectories (via their default.nix) and sibling .nix
# files. default.nix is always skipped (it is the file doing the importing);
# `except` names further files to skip.
#
#   imports = import ../lib/import-dir.nix { inherit lib; } { dir = ./.; };
{ lib }:

{ dir, except ? [ ] }:

let
  skip = [ "default.nix" ] ++ except;
  isModule = name: type:
    type == "directory"
    || (type == "regular" && lib.hasSuffix ".nix" name && !(lib.elem name skip));
in
map (name: dir + "/${name}")
  (builtins.attrNames (lib.filterAttrs isModule (builtins.readDir dir)))
