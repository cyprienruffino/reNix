# AppLoad: runs apps inside xochitl (a xovi extension, appload.so). Built as
# its xovi/make.sh builds it, without qmake: its sources with the xovi
# template's, its QML resources compiled in (rcc -g cpp), and Qt's symbols
# left for xochitl's Qt to resolve.
{ mkXochitlLibrary, callPackage, fetchFromGitHub, python3, qtPkgs, ... }:

let
  xovi = callPackage ../xovi/source.nix { };
  qtTools = "${qtPkgs.buildPackages.qt6.qtbase}/libexec";
  inherit (qtPkgs.qt6) qtbase qtdeclarative;
  includes = map (dir: "-I${dir}") [
    "${qtbase}/include" "${qtbase}/include/QtCore" "${qtbase}/include/QtGui"
    "${qtdeclarative}/include" "${qtdeclarative}/include/QtQml" "${qtdeclarative}/include/QtQuick"
    "${qtdeclarative}/include/QtQuickControls2"
  ];
in
mkXochitlLibrary {
  pname = "appload";
  version = "0.6.0";
  src = callPackage ./source.nix { };
  nativeBuildInputs = [ python3 ];

  buildPhase = ''
    runHook preBuild
    mkdir work
    cp -r src work/
    cp -r xovi/template/. work/
    # The resources' data, up to the code registering them (main.cpp does)
    ${qtTools}/rcc --no-compress -g cpp resources/resources.qrc -o resources.full.cpp
    sed '/#ifdef _MSC_VER/,/#endif/d' resources.full.cpp > resources.nomsc.cpp
    sed -n '/#ifdef/q;p' resources.nomsc.cpp > work/resources.cpp
    cd work
    python3 ${xovi}/util/xovigen.py -o xovi.cpp -H xovi.h appload.xovi
    # appload.pro's HEADERS, through moc
    for header in $(grep -l Q_OBJECT src/AppLoad.h src/AppLoadCoordinator.h src/library.h \
        src/AppLibrary.h src/qtfb/FBController.h src/qtfb/fbmanagement.h src/keyboard/layout.h src/Launcher.h); do
      ${qtTools}/moc "$header" -o "$(dirname "$header")/moc_$(basename "''${header%.h}").cpp"
    done
    $CXX -std=c++17 -O2 -fPIC -shared -DQT_NO_DEBUG ${toString includes} -I. -Isrc \
      -o appload.so xovi.cpp src/main.cpp src/management.cpp src/AppLoad.cpp \
      src/AppLoadCoordinator.cpp src/library.cpp src/libraryexternals.cpp \
      src/qtfb/fbmanagement.cpp src/qtfb/FBController.cpp src/keyboard/layout.cpp \
      $(find src -name 'moc_*.cpp')
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm644 appload.so $out/appload.so
    runHook postInstall
  '';
  meta.license = "GPL-3.0";
}
