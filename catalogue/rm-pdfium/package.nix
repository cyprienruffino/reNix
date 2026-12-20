# rm-pdfium: opens PDFs xochitl can't, through PDFium (xovi-message-broker)
{ mkXochitlLibrary, callPackage, fetchFromGitHub, python3, ... }:

let
  xovi = callPackage ../xovi/source.nix { };
  version = "0.2.1";
in
mkXochitlLibrary {
  pname = "rm-pdfium";
  inherit version;
  src = fetchFromGitHub {
    owner = "rmitchellscott";
    repo = "rm-pdfium";
    rev = "v${version}";
    hash = "sha256-9tomnuAQOhsSYyqBmchlm9y+IvunG4yw861/F31JxFI=";
  };
  nativeBuildInputs = [ python3 ];
  # As its rm-pdfium.pro (plain C, no Qt)
  buildPhase = ''
    runHook preBuild
    python3 ${xovi}/util/xovigen.py -o xovi.c -H xovi.h rm-pdfium.xovi
    $CC $CFLAGS -fPIC -shared -I. -o rm-pdfium.so src/main.c xovi.c -ldl
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm644 rm-pdfium.so $out/rm-pdfium.so
    runHook postInstall
  '';
  passthru.renix.needs = [ "xovi-message-broker" ];
  meta.license = "GPL-3.0-only";
}
