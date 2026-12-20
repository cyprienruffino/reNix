# A Qt xovi extension of rm-xovi-extensions, built as its qmake project
# would (without qmake): its headers with Q_OBJECT through moc, its .xovi
# file through xovigen, and Qt's symbols left for xochitl's Qt to resolve.
{ mkXochitlLibrary, callPackage, python3, qtPkgs }:

{ pname, dir, sources, headers ? [ ], xoviFile ? null, license ? "GPL-3.0" }:

let
  src = callPackage ./source.nix { };
  xovi = callPackage ../xovi/source.nix { };
  qtTools = "${qtPkgs.buildPackages.qt6.qtbase}/libexec";
  inherit (qtPkgs.qt6) qtbase qtdeclarative;
  includes = map (dir: "-I${dir}") [
    "${qtbase}/include" "${qtbase}/include/QtCore" "${qtbase}/include/QtGui"
    "${qtdeclarative}/include" "${qtdeclarative}/include/QtQml" "${qtdeclarative}/include/QtQuick"
  ];
in
mkXochitlLibrary {
  inherit pname src;
  version = "19.0.1";
  sourceRoot = "${src.name}/${dir}";
  nativeBuildInputs = [ python3 ];

  buildPhase = ''
    runHook preBuild
    ${if xoviFile == null then "" else "python3 ${xovi}/util/xovigen.py -o xovi.cpp -H xovi.h ${xoviFile}"}
    mocs=""
    for header in $(grep -l Q_OBJECT ${toString headers} /dev/null); do
      moc="moc_$(basename "''${header%.h}").cpp"
      ${qtTools}/moc "$header" -o "$moc"
      mocs="$mocs $moc"
    done
    $CXX -std=c++17 $CXXFLAGS -fPIC -shared -DQT_NO_DEBUG ${toString includes} -I. \
      -o ${pname}.so ${toString sources} ${if xoviFile == null then "" else "xovi.cpp"} $mocs
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm644 ${pname}.so $out/${pname}.so
    runHook postInstall
  '';
  meta.license = license;
}
