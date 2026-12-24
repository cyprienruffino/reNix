# Vellum's packages, built from their own VELBUILDs. vellum/index.json lists
# them (vellum/import.sh), so nothing here parses bash. Each package or
# subpackage becomes a derivation that fetches its sources by their
# checksums, then runs the VELBUILD's unpack() and package() with $pkgdir set
# to its output, which mirrors the tablet's / (home/root/...). Its hooks are
# kept as scripts in share/renix/vellum/hooks/, run by modules/vellum.
#
# Packages that compile in build() (in their own container images) build in
# Nix's version of that image (vellum/toolchains): one derivation runs the
# build, which each package or subpackage then takes its files from. Those
# whose image isn't there are left out.
# toolchainFeatures: what building a compiled package (and its SDKs and
# downloads) requires of the machine. Only reNix's CI declares
# renix-toolchains, so a tablet that misses the cache stops at once rather
# than downloading SDKs to build it; a local test may pass [ ].
{ lib, pkgs, vellum, index, qtPkgs, toolchainFeatures ? [ "renix-toolchains" ] }:

let
  # Vellum's sources and the index must come from the same commit
  checked =
    if index.rev == vellum.rev then index
    else throw "reNix: vellum/index.json was made from Vellum ${index.rev}, but the vellum input is ${vellum.rev}: run vellum/import.sh";

  fetchSource = source:
    if source.local or false
    then "${vellum}/packages/${source.pkg}/${source.name}"
    else pkgs.fetchurl { inherit (source) url sha512; name = lib.strings.sanitizeDerivationName source.name; };

  builds = import ../../vellum/toolchains { inherit lib pkgs qtPkgs toolchainFeatures; };
  velbuildCopiesFromVellum = pkg:
    builtins.match ".*cp -ar? /home/root/\\.vellum/.*" (builtins.readFile "${vellum}/packages/${pkg}/VELBUILD") != null;

  # Each package's fixes (vellum/fixes.nix)
  fixOf = pkg: builds.fixes.${pkg} or { };
  # What a switch says of a package: those whose files differ from Vellum's
  noticeOf = pkg: let f = fixOf pkg; in
    if f ? fixup || f ? dropDepends || f.recipe or false then f.why else null;

  # reNix's own recipes, in place of Vellum's of the same name: each one in
  # vellum/fixes.nix, saying why
  recipes = lib.mapAttrs (pkg: drv:
    if !((fixOf pkg).recipe or false)
    then throw "reNix: vellum/recipes/${pkg} has no entry with recipe = true in vellum/fixes.nix"
    else drv // { passthru = drv.passthru // { vellum = drv.passthru.vellum // { fix = noticeOf pkg; }; }; })
    (import ../../vellum/recipes { inherit lib pkgs qtPkgs toolchainFeatures; });

  # What a compiled package's derivations depend on first: nothing to build,
  # only toolchainFeatures to require, so that a machine without them stops
  # before fetching anything (the compilers are in cache.nixos.org)
  gate = if toolchainFeatures == [ ] then null else derivation {
    name = "renix-toolchains-gate";
    system = pkgs.stdenv.buildPlatform.system;
    builder = "/bin/sh";
    args = [ "-c" "echo > $out" ];
    requiredSystemFeatures = toolchainFeatures;
  };
  imageOf = info: builds.images.${info.image} or null;

  # What every step runs first: the sources in $srcdir (or, with tree, a
  # build's), abuild's defaults, then the VELBUILD, sourced
  prelude = { pkg, info, subname ? pkg, out ? "$out", tree ? null }:
    let
      sources = map (s: { inherit (s) name; path = fetchSource (s // { inherit pkg; }); }) info.sources;
    in ''
        export CARCH=aarch64 pkgname=${lib.escapeShellArg pkg} subpkgname=${lib.escapeShellArg subname}
        # startdir: the recipe's folder, with its local files, as abuild has it
        export srcdir="$NIX_BUILD_TOP/src" pkgdir="${out}" subpkgdir="${out}" startdir=${vellum}/packages/${pkg}
        # Where abuild keeps the downloaded sources: here, $srcdir has them
        export SRCDEST="$srcdir"
        # Alpine's busybox has unzip, which some recipes call
        export PATH="${pkgs.unzip}/bin:$PATH"
        mkdir -p "$srcdir"
        ${if tree != null then ''
          cp -a ${tree}/. "$srcdir"/
          chmod -R u+w "$srcdir"
        '' else lib.concatMapStrings (s: ''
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

        # abuild's messages, on stderr
        msg() { printf '>>> %s: %s\n' "$pkgname" "$*" >&2; }
        msg2() { printf '    %s\n' "$*" >&2; }
        plain() { printf '    %s\n' "$*" >&2; }
        warning() { printf '>>> WARNING: %s: %s\n' "$pkgname" "$*" >&2; }
        warning2() { printf '    %s\n' "$*" >&2; }
        error() { printf '>>> ERROR: %s: %s\n' "$pkgname" "$*" >&2; }
        error2() { printf '    %s\n' "$*" >&2; }
        die() { error "$@"; exit 1; }

        # abuild's default unpacking: archives, extracted into $srcdir
        default_unpack() {
          for f in "$srcdir"/*; do
            case "$f" in
              *.tar.gz|*.tgz|*.tar.bz2|*.tar.xz|*.tar) tar -xf "$f" -C "$srcdir" ;;
              *.zip) unzip -qo "$f" -d "$srcdir" ;;
            esac
          done
        }

        set +u
        . ${vellum}/packages/${pkg}/VELBUILD
        ${lib.optionalString (tree == null) ''
          if declare -F unpack >/dev/null; then unpack; else default_unpack; fi
        ''}
        # As abuild does, each step runs in $builddir when it exists
        builddir=''${builddir:-$srcdir/$pkgname-$pkgver}
        if [ -d "$builddir" ]; then cd "$builddir"; fi
      '';

  # What a package's build would download, fetched by its pinned hash
  fetchFor = pkg: info: let f = (fixOf pkg).fetch or null; in
    if f == null then null else pkgs.stdenvNoCC.mkDerivation {
      name = "${pkg}-${info.version}-r${info.release}-fetched";
      nativeBuildInputs = f.tools ++ [ pkgs.cacert ];
      inherit gate;
      outputHashMode = "recursive";
      outputHashAlgo = "sha256";
      outputHash = f.hash;
      requiredSystemFeatures = toolchainFeatures;
      SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
      buildCommand = prelude { inherit pkg info; } + f.fetch;
    };

  # A compiled package's output for each of its packages: "out" for the
  # main one, the subpackage's name otherwise (as a shell variable's)
  outputNameOf = info: entry:
    if entry.function == "" then "out"
    else lib.replaceStrings [ "-" "." "+" ] [ "_" "_" "_" ] entry.name;

  # A compiled package's build(), in its image's environment, stripped as
  # vbuild does (unless options has !strip), then each package's step into
  # its own output: the build's tree isn't kept.
  # It runs in a root laid out like the image's (bubblewrap): /home/root and
  # /root writable (not kept), /bin/sh, /bin/bash, /usr/bin/env, and the SDKs also in /opt/codex,
  # where the image has them.
  buildFor = pkg: info:
    let
      image = imageOf info;
      fetched = fetchFor pkg info;
      script = pkgs.writeText "${pkg}-vbuild.sh" (''
        set -eo pipefail
        # The image has no build tools set: not the ones Nix's environment
        # sets for the build machine (strip would be the PC's)
        unset CC CXX CPP AR AS LD NM OBJCOPY OBJDUMP RANLIB READELF SIZE STRINGS STRIP
      '' + prelude { inherit pkg info; out = "$NIX_BUILD_TOP/pkg"; } + ''
        ${lib.optionalString (fetched != null) ((fixOf pkg).fetch.use fetched)}
        # build(), keeping the environment it leaves: vbuild strips with it
        # (the SDK it sourced last)
        ( build; export -p > "$NIX_BUILD_TOP/build.env" )
        ${lib.optionalString (!lib.elem "!strip" info.options) ''
          # vbuild's stripping: every ELF file the build's strip knows
          (
            set +u
            . "$NIX_BUILD_TOP/build.env"
            STRIP=''${STRIP:-''${CROSS_COMPILE}strip}
            OBJDUMP=''${OBJDUMP:-''${CROSS_COMPILE}objdump}
            formats=" $("$STRIP" --info | sed -n 's/^\([a-z0-9][a-z0-9._-]*\)$/\1/p' | grep '^elf' | tr '\n' ' ') "
            find "$srcdir" -type f | while IFS= read -r f; do
              fmt=$("$OBJDUMP" -f "$f" 2>/dev/null | sed -n 's/.*file format \([a-z0-9][a-z0-9._-]*\).*/\1/p' | head -n 1 || true)
              if [ -n "$fmt" ] && [[ "$formats" == *" $fmt "* ]]; then
                "$STRIP" --strip-unneeded "$f" || echo "strip failed: $f"
              fi
            done
          )
        ''}
        ${lib.concatMapStrings (entry: ''
          (
            o="''$${outputNameOf info entry}"
            ${packageStep pkg entry}${lib.concatMapStrings (f: "\n" + f) (lib.filter (f: f != "") [ (image.fixup or "") ((fixOf pkg).fixup or "") ])}
          )
        '') ([ info.main ] ++ info.subpackages)}
      '');
    in
    pkgs.stdenv.mkDerivation ({
      name = "${pkg}-${info.version}-r${info.release}-build";
      nativeBuildInputs = image.tools ++ (with pkgs; [ bubblewrap bc file git lzop python3 zstd which perl ]);
      outputs = map (outputNameOf info) ([ info.main ] ++ info.subpackages);
      requiredSystemFeatures = toolchainFeatures;
      inherit gate;
      dontFixup = true;
      # The tablet's files only: not the SDKs, the build tools, nor what was
      # fetched for it
      disallowedReferences = image.sdks ++ image.buildOnly or [ ] ++ lib.optional (fetched != null) fetched;
      passthru = { inherit (image) sdks; inherit fetched; };
      buildCommand = ''
        mkdir -p "$NIX_BUILD_TOP/home-root" "$NIX_BUILD_TOP/root"
        bwrap --die-with-parent --tmpfs / \
          --bind /nix /nix --bind "$NIX_BUILD_TOP" "$NIX_BUILD_TOP" \
          --dev /dev --proc /proc --tmpfs /tmp --ro-bind /etc /etc \
          --symlink "$(command -v bash)" /bin/sh --symlink "$(command -v bash)" /bin/bash \
          --bind "$NIX_BUILD_TOP/home-root" /home/root --bind "$NIX_BUILD_TOP/root" /root \
          ${lib.concatMapStrings (sdk: "--ro-bind ${sdk} ${sdk.installDir} ") image.sdks}\
          ${lib.concatStrings (lib.mapAttrsToList (path: from: "--ro-bind ${from} ${path} ") image.binds or { })}\
          --symlink "$(command -v env)" /usr/bin/env --symlink "$(command -v bash)" /usr/bin/bash \
          --dir /usr/local/bin --setenv PATH "$PATH:/usr/local/bin" \
          --setenv HOME /root --setenv LC_ALL C.UTF-8 --chdir "$NIX_BUILD_TOP" -- \
          bash ${script}
      '';
    } // lib.mapAttrs (_: toString) (image.env or { }));

  # One package's (or subpackage's) step, into $o: its package(), its
  # systemd units, the list of what's outside /home/root, and its hooks
  # $pkgdir is the main package's output, as in abuild: subpackages run
  # after it, and may move files from it into theirs (foo-doc's man pages)
  packageStep = pkg: entry: ''
        export pkgdir="$out" subpkgdir="$o" subpkgname=${lib.escapeShellArg entry.name}
        mkdir -p "$o"
        ${lib.optionalString (entry.function != "") ''
          unset -f package
          ${entry.function}
        ''}
        package

        # The hooks, each re-sourcing the VELBUILD on the tablet, as Vellum does
        meta="$o/share/renix/vellum"
        mkdir -p "$meta/hooks"

        # Its systemd units (systemdunits, from $srcdir): Vellum's hooks copy
        # them into /etc; reNix's installer does instead (modules/vellum)
        ${lib.concatMapStrings (unit: ''
          install -Dm644 "$srcdir"/${lib.escapeShellArg unit} "$meta/units/"${lib.escapeShellArg (baseNameOf unit)}
        '') (entry.units or [ ])}

        # What lies outside /home/root (system files: units in /etc...), and
        # the empty folders, which linking files alone wouldn't create
        (cd "$o" && find . -mindepth 1 -maxdepth 1 ! -name home ! -name share) > "$meta/outside"
        (cd "$o" && find home -mindepth 1 -maxdepth 1 ! -name root) >> "$meta/outside"
        if [ -d "$o/home/root" ]; then
          (cd "$o/home/root" && find . -mindepth 1 -type d -empty) > "$meta/dirs"
        else
          : > "$meta/dirs"
        fi
        cp ${vellum}/packages/${pkg}/VELBUILD "$meta/VELBUILD"${lib.optionalString (velbuildCopiesFromVellum pkg) ''

        # Its hooks' copies from ~/.vellum into the system (cp -a): of the
        # files, not of the links into the store that reNix puts there
        sed -i 's|cp -a\(r\?\) /home/root/\.vellum/|cp -a\1L /home/root/.vellum/|g' "$meta/VELBUILD"''}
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

  passthruFor = pkg: info: entry: {
    vellum = {
      inherit pkg; inherit (entry) hooks;
      depends = lib.subtractLists ((fixOf pkg).dropDepends or [ ]) entry.depends;
      fix = noticeOf pkg;
      # Built by reNix's CI (ci/package.nix)
      compiled = info.build;
      units = map baseNameOf (entry.units or [ ]);
    };
  };
  metaFor = info: entry: {
    description = entry.description;
    homepage = info.url;
    license = info.license;
    platforms = [ "aarch64-linux" ];
  };

  # A package (or subpackage) that doesn't compile: its own derivation
  # A VELBUILD that doesn't compile: its package() and each subpackage's,
  # in order, each into its own output (outputNameOf), as abuild runs them
  packFor = pkg: info:
    pkgs.stdenvNoCC.mkDerivation {
      name = "${pkg}-${info.version}-r${info.release}";
      outputs = map (outputNameOf info) ([ info.main ] ++ info.subpackages);
      dontUnpack = true;
      dontFixup = true; # prebuilt for the tablet: no patching, no stripping
      buildCommand = prelude { inherit pkg info; } + lib.concatMapStrings (entry: ''
        (
          o="''$${outputNameOf info entry}"
          ${packageStep pkg entry}
        )
      '') ([ info.main ] ++ info.subpackages);
    };

  # A package or subpackage: its output of its VELBUILD's derivation
  mkPackage = pkg: info: entry:
    let
      build = if info.build then buildFor pkg info else packFor pkg info;
      output = build.${outputNameOf info entry};
    in
    output // {
      pname = entry.name;
      version = "${info.version}-r${info.release}";
      passthru = build.passthru or { } // passthruFor pkg info entry;
      meta = metaFor info entry;
    };

  # Every package and subpackage, by name
  supported = lib.filterAttrs (pkg: info:
    !(recipes ? ${pkg})
    && (!info.build || (imageOf info != null && !((fixOf pkg).leftOut or false)))
    && (lib.elem "aarch64" info.arch || lib.elem "noarch" info.arch)) checked.packages;
in
lib.concatMapAttrs (pkg: info:
  { ${info.main.name} = mkPackage pkg info info.main; }
  // lib.listToAttrs (map (sub: lib.nameValuePair sub.name (mkPackage pkg info sub)) info.subpackages)
) supported // recipes
