# rm-stylus: actions for the stylus's buttons
{ mkXochitlLibrary, callPackage, fetchFromGitHub, python3, qtPkgs, ... }:

let
  xovi = callPackage ../xovi/source.nix { };
  version = "0.3.0";
  inherit (qtPkgs.qt6) qtbase qtdeclarative;
  qtCflags = toString (map (dir: "-I${dir}") [
    "${qtbase}/include" "${qtbase}/include/QtCore" "${qtbase}/include/QtGui"
    "${qtdeclarative}/include" "${qtdeclarative}/include/QtQml"
  ]);
in
mkXochitlLibrary {
  pname = "rm-stylus";
  inherit version;
  src = fetchFromGitHub {
    owner = "rmitchellscott";
    repo = "rm-stylus";
    rev = "v${version}";
    hash = "sha256-NAP0N1edyIgqvRCim8UTTEHvBGwHCiqHorSnDXBuqOc=";
  };
  nativeBuildInputs = [ python3 ];
  # Its Makefile, with what the reMarkable SDK's environment would give it
  buildPhase = ''
    runHook preBuild
    make build ARCH=aarch64 CC="$CC" CXX="$CXX" XOVI_REPO=${xovi} VERSION=v${version} \
      QT_CFLAGS="${qtCflags}" QT_PRIVATE=/nonexistent \
      MOC=${qtPkgs.buildPackages.qt6.qtbase}/libexec/moc
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm644 rm-stylus-aarch64.so $out/rm-stylus.so
    runHook postInstall
  '';
  meta.license = "MIT";
}
