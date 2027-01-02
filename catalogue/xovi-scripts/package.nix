# xovi's scripts, from rm-xovi-extensions' xovi-setup: ~/xovi/start (xochitl
# with xovi), stock (without), debug, and rebuild_hashtable (the hashtab of
# xochitl's QML, for qt-resource-rebuilder), with qt-resource-rebuilder's
# service drop-in and debug script
{ stdenvNoCC, callPackage, ... }:

stdenvNoCC.mkDerivation {
  pname = "xovi-scripts";
  version = "19.0.1";
  src = callPackage ../xovi-extensions/source.nix { };
  dontBuild = true;
  dontPatchShebangs = true;
  installPhase = ''
    runHook preInstall
    cd xovi-setup
    for script in start stock debug rebuild_hashtable; do
      install -Dm755 $script $out/$script
    done
    install -Dm644 services/xochitl.service/qt-resource-rebuilder.conf $out/services/xochitl.service/qt-resource-rebuilder.conf
    install -Dm755 scripts/debug/qt-resource-rebuilder.sh $out/scripts/debug/qt-resource-rebuilder.sh
    # start copies services/<unit>/ into the unit's drop-ins, links as links:
    # a .conf would go with the generation it links to, and a unit that
    # crashed after that restarted without xovi's whole environment (xochitl
    # then aborts until the tablet reboots). The files themselves, then; the
    # folders stay links
    substituteInPlace $out/start --replace-fail \
      '    cp -ra "$source_dir/." "$target_dir"' \
      '    cp -ra "$source_dir/." "$target_dir"
        for conf in "$source_dir"/*.conf; do
            rm -f "$target_dir/$(basename "$conf")"
            cp -L "$conf" "$target_dir/"
        done'
    runHook postInstall
  '';
  meta.license = "GPL-3.0";
}
