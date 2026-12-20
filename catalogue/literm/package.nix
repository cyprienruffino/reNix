# literm: a terminal inside xochitl (QML), as its literm.pro builds it,
# without qmake
{ mkXochitlLibrary, callPackage, fetchFromGitHub, python3, qtPkgs, ... }:

let
  xovi = callPackage ../xovi/source.nix { };
  version = "0.1.7";
  qtTools = "${qtPkgs.buildPackages.qt6.qtbase}/libexec";
  inherit (qtPkgs.qt6) qtbase qtdeclarative;
  includes = toString (map (dir: "-I${dir}") [
    "${qtbase}/include" "${qtbase}/include/QtCore" "${qtbase}/include/QtGui"
    "${qtdeclarative}/include" "${qtdeclarative}/include/QtQml" "${qtdeclarative}/include/QtQuick"
  ]);
in
mkXochitlLibrary {
  pname = "literm";
  inherit version;
  src = fetchFromGitHub {
    owner = "asivery";
    repo = "rm-literm";
    rev = "v${version}";
    fetchSubmodules = true;
    hash = "sha256-YKyfhVzc5UDIFWQSDjnZ9iMu5M7x/ytUpKsQIng5C9E=";
  };
  nativeBuildInputs = [ python3 ];
  buildPhase = ''
    runHook preBuild
    python3 ${xovi}/util/xovigen.py -o xovi.c -H xovi.h literm.xovi
    mocs=""
    for header in $(grep -l Q_OBJECT ptyiface.h terminal.h textrender.h version.h utilities.h keyloader.h parser.h); do
      ${qtTools}/moc "$header" -o "moc_''${header%.h}.cpp"
      mocs="$mocs moc_''${header%.h}.cpp"
    done
    ${qtTools}/rcc -name resources resources.qrc -o qrc_resources.cpp
    $CC $CFLAGS -fPIC -I. -c xovi.c xovibase.c
    $CXX -std=c++17 $CXXFLAGS -fPIC -shared -DQT_NO_DEBUG ${includes} -I. -o literm.so \
      xovi.o xovibase.o main.cpp terminal.cpp textrender.cpp ptyiface.cpp utilities.cpp \
      keyloader.cpp parser.cpp qrc_resources.cpp $mocs -lutil
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm644 literm.so $out/literm.so
    runHook postInstall
  '';
  passthru.renix.needs = [ "qt-resource-rebuilder" ];
  meta.license = "GPL-2.0";
}
