# mkXochitlLibrary: a library loaded into xochitl's process (xovi, its
# extensions, AppLoad's shims...), rather than a Nix program. It must fit
# that process: built with nixpkgs-qt's toolchain (the tablet's Qt version,
# 6.10, and an older glibc than the tablet's 2.43), linked against the
# libraries by name only (no store paths in its RPATH: the tablet's own
# libraries resolve them), and not patched by Nix's fixup.
#
#   mkXochitlLibrary { pname; version; src; ... }
#
# As stdenv.mkDerivation; the install phase must put the libraries in $out
# (any depth). After it, each ELF file in $out is checked: no store path in
# its RPATH or RUNPATH (removed if a build tool added one, e.g. qmake), and
# no glibc symbol newer than the tablet's.
{ lib, qtPkgs }:

let
  # The tablet's glibc (reMarkable OS 3.29)
  tabletGlibc = "2.43";
in
args:

qtPkgs.stdenv.mkDerivation (args // {
  # No store paths in the RPATH: the cc wrapper adds none
  NIX_DONT_SET_RPATH = 1;
  NIX_NO_SELF_RPATH = 1;
  dontWrapQtApps = true;
  dontFixup = true;

  # The reMarkable SDK's environment sets these, which plain Makefiles use
  CFLAGS = args.CFLAGS or "-O2";
  CXXFLAGS = args.CXXFLAGS or "-O2";

  # GCC 14 made these errors; xovigen's glue (and upstream code built with
  # the reMarkable SDK's compiler) relies on them being warnings
  NIX_CFLAGS_COMPILE = toString ([
    "-Wno-error=int-conversion"
    "-Wno-error=incompatible-pointer-types"
    "-Wno-error=implicit-function-declaration"
  ] ++ lib.toList (args.NIX_CFLAGS_COMPILE or [ ]));

  nativeBuildInputs = [ qtPkgs.buildPackages.patchelf ] ++ args.nativeBuildInputs or [ ];

  postInstall = (args.postInstall or "") + ''
    for file in $(find "$out" -type f); do
      head -c 4 "$file" | grep -q ELF || continue
      if $READELF -d "$file" | grep -E "R(UN)?PATH" | grep -q /nix/store; then
        echo "Removing the store paths from $file's RPATH"
        patchelf --remove-rpath "$file"
      fi
      newest=$($READELF -V "$file" | grep -o "GLIBC_[0-9.]*" | sed s/GLIBC_// | sort -V | tail -n 1)
      if [ -n "$newest" ] && [ "$(printf '%s\n%s\n' "$newest" ${tabletGlibc} | sort -V | tail -n 1)" != ${tabletGlibc} ]; then
        echo "$file needs glibc $newest, newer than the tablet's ${tabletGlibc}" >&2
        exit 1
      fi
      echo "$file needs: $($READELF -d "$file" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p' | tr '\n' ' ')"
    done
  '';

  meta = { platforms = [ "aarch64-linux" ]; } // args.meta or { };
})
