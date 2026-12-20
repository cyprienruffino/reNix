# mkXoviExtension: a xovi extension, a .so loaded into xochitl, from plain
# C++ sources (mkXochitlLibrary), with Qt's symbols left for xochitl's Qt
# to resolve. Headers with Q_OBJECT go through moc.
#
#   mkXoviExtension { pname; version; src; qtModules ? [ "Core" "Gui" "Qml" ]; }
#
# Installs $out/<pname>.so.
{ lib, qtPkgs, mkXochitlLibrary }:

{ pname, version, src, qtModules ? [ "Core" "Gui" "Qml" ], ... }@args:

let
  inherit (qtPkgs.qt6) qtbase qtdeclarative;
  moc = "${qtPkgs.buildPackages.qt6.qtbase}/libexec/moc"; # runs on the build machine
  includes = lib.concatMapStringsSep " " (dir: "-I${dir}") ([
    "${qtbase}/include"
    "${qtdeclarative}/include"
  ] ++ map (m: if lib.elem m [ "Qml" "Quick" ] then "${qtdeclarative}/include/Qt${m}" else "${qtbase}/include/Qt${m}") qtModules);
in
mkXochitlLibrary ((removeAttrs args [ "qtModules" ]) // {
  inherit pname version src;

  buildPhase = args.buildPhase or ''
    runHook preBuild
    for header in $(grep -l Q_OBJECT *.h || true); do
      ${moc} "$header" -o "moc_''${header%.h}.cpp"
    done
    $CXX -std=c++17 -O2 -fPIC -shared -DQT_NO_DEBUG ${includes} \
      -o ${pname}.so *.cpp

    # Qt's symbols are left undefined on purpose; undefined symbols of the
    # extension's own classes (a header moc missed) would only fail when
    # xochitl loads it, crashing xochitl. Catch them here.
    if $NM -D -C --undefined-only ${pname}.so \
      | grep -E "vtable for [A-PR-Za-z][A-Za-z0-9_]*$| [A-PR-Za-z][A-Za-z0-9_]*::staticMetaObject$"; then
      echo "Undefined symbols of the extension's own classes" >&2
      exit 1
    fi
    runHook postBuild
  '';

  installPhase = args.installPhase or ''
    runHook preInstall
    install -Dm644 ${pname}.so $out/${pname}.so
    runHook postInstall
  '';
})
