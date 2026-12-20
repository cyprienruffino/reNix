# Whether the PC's cross builds are byte-identical to the tablets' native
# builds: both sides' content-addressed paths, by package. A path depends on
# the contents only, so equal paths are identical builds.
#
#   native.<name>: the tablet's build (on aarch64)
#   cross.<name>:  the PC's cross build, as renix-deploy publishes it (on
#                  x86_64): a content-addressed copy, linked against the
#                  libraries' own copies
#
# ci/identical.sh builds one side; .github/workflows/identical.yml both.
{ reNix ? builtins.getFlake (toString ../.) }:

let
  inherit (reNix.inputs) nixpkgs;
  inherit (nixpkgs) lib;
  native = reNix.lib.packagesFor nixpkgs.legacyPackages.aarch64-linux;
  copy = name: drv: import ../deploy/copy.nix {
    inherit drv nixpkgs;
    inherit (native.${name}) name;
  };
  libraries = lib.genAttrs reNix.lib.libraries (name: copy name (reNix.lib.crossPackagesWith { }).${name});
in
{
  inherit native;
  cross = lib.mapAttrs copy (reNix.lib.crossPackagesWith libraries);
}
