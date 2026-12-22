# Vellum's packages, built from their own VELBUILDs. vellum/index.json lists
# them (vellum/import.sh), so nothing here parses bash. Each package or
# subpackage becomes a derivation that fetches its sources by their
# checksums, then runs the VELBUILD's unpack() and package() with $pkgdir set
# to its output, which mirrors the tablet's / (home/root/...). Its hooks are
# kept as scripts in share/renix/vellum/hooks/, run by modules/vellum.
#
# Packages that compile in build() (in their own container images) aren't
# supported yet: they're left out.
{ lib, pkgs, vellum, index }:

let
  # Vellum's sources and the index must come from the same commit
  checked =
    if index.rev == vellum.rev then index
    else throw "reNix: vellum/index.json was made from Vellum ${index.rev}, but the vellum input is ${vellum.rev}: run vellum/import.sh";

  fetchSource = source:
    if source.local or false
    then "${vellum}/packages/${source.pkg}/${source.name}"
    else pkgs.fetchurl { inherit (source) url sha512; name = lib.strings.sanitizeDerivationName source.name; };

  mkPackage = pkg: info: entry:
    let
      sources = map (s: { inherit (s) name; path = fetchSource (s // { inherit pkg; }); }) info.sources;
    in
    pkgs.stdenvNoCC.mkDerivation {
      pname = entry.name;
      version = "${info.version}-r${info.release}";
      dontUnpack = true;
      dontFixup = true; # prebuilt for the tablet: no patching, no stripping

      buildCommand = ''
        export CARCH=aarch64 pkgname=${lib.escapeShellArg pkg} subpkgname=${lib.escapeShellArg entry.name}
        export srcdir="$PWD/src" pkgdir="$out" subpkgdir="$out" startdir="$PWD"
        mkdir -p "$srcdir" "$out"
        ${lib.concatMapStrings (s: ''
          cp -r ${s.path} "$srcdir"/${lib.escapeShellArg s.name}
          chmod -R u+w "$srcdir"/${lib.escapeShellArg s.name}
        '') sources}
        cd "$srcdir"

        # Root owns everything on the tablet: install's -o/-g can't work here
        install() {
          local args=()
          while [ $# -gt 0 ]; do
            case "$1" in
              -o|-g) shift 2 ;;
              *) args+=("$1"); shift ;;
            esac
          done
          command install "''${args[@]}"
        }

        # abuild's default unpacking: archives, extracted into $srcdir
        default_unpack() {
          for f in "$srcdir"/*; do
            case "$f" in
              *.tar.gz|*.tgz|*.tar.bz2|*.tar.xz|*.tar) tar -xf "$f" -C "$srcdir" ;;
              *.zip) ${pkgs.unzip}/bin/unzip -qo "$f" -d "$srcdir" ;;
            esac
          done
        }

        set +u
        . ${vellum}/packages/${pkg}/VELBUILD
        if declare -F unpack >/dev/null; then unpack; else default_unpack; fi
        # As abuild does, package() runs in $builddir when it exists
        builddir=''${builddir:-$srcdir/$pkgname-$pkgver}
        if [ -d "$builddir" ]; then cd "$builddir"; fi
        ${lib.optionalString (entry.function != "") ''
          unset -f package
          ${entry.function}
        ''}
        package

        # The hooks, each re-sourcing the VELBUILD on the tablet, as Vellum does
        meta="$out/share/renix/vellum"
        mkdir -p "$meta/hooks"

        # Its systemd units (systemdunits, from $srcdir): Vellum's hooks copy
        # them into /etc; reNix's installer does instead (modules/vellum)
        ${lib.concatMapStrings (unit: ''
          install -Dm644 "$srcdir"/${lib.escapeShellArg unit} "$meta/units/"${lib.escapeShellArg (baseNameOf unit)}
        '') (entry.units or [ ])}

        # What lies outside /home/root (system files: units in /etc...), and
        # the empty folders, which linking files alone wouldn't create
        (cd "$out" && find . -mindepth 1 -maxdepth 1 ! -name home ! -name share) > "$meta/outside"
        (cd "$out" && find home -mindepth 1 -maxdepth 1 ! -name root) >> "$meta/outside"
        if [ -d "$out/home/root" ]; then
          (cd "$out/home/root" && find . -mindepth 1 -type d -empty) > "$meta/dirs"
        else
          : > "$meta/dirs"
        fi
        cp ${vellum}/packages/${pkg}/VELBUILD "$meta/VELBUILD"
        ${lib.concatMapStrings (hook: ''
          cat > "$meta/hooks/${hook}" <<HOOK
        #!/bin/bash
        export CARCH=aarch64 pkgname=${pkg} subpkgname=${entry.name}
        . "$meta/VELBUILD"
        ${lib.optionalString (entry.function != "") "${entry.function} >/dev/null"}
        ${hook}
        HOOK
          chmod +x "$meta/hooks/${hook}"
        '') entry.hooks}
      '';

      passthru.vellum = {
        inherit pkg; inherit (entry) depends hooks;
        units = map baseNameOf (entry.units or [ ]);
      };
      meta = {
        description = entry.description;
        homepage = info.url;
        license = info.license;
        platforms = [ "aarch64-linux" ];
      };
    };

  # Every package and subpackage, by name
  supported = lib.filterAttrs (_: info:
    !info.build && (lib.elem "aarch64" info.arch || lib.elem "noarch" info.arch)) checked.packages;
in
lib.concatMapAttrs (pkg: info:
  { ${info.main.name} = mkPackage pkg info info.main; }
  // lib.listToAttrs (map (sub: lib.nameValuePair sub.name (mkPackage pkg info sub)) info.subpackages)
) supported
