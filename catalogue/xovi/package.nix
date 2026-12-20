# xovi: loads extensions into xochitl (LD_PRELOAD), as ~/xovi/xovi.so
{ mkXochitlLibrary, callPackage, cmake, ... }:

let
  src = callPackage ./source.nix { };
in
mkXochitlLibrary {
  pname = "xovi";
  version = "0.3.3";
  inherit src;
  nativeBuildInputs = [ cmake ];
  installPhase = ''
    runHook preInstall
    install -Dm644 xovi.so $out/xovi.so
    runHook postInstall
  '';
  passthru.xovigen = "${src}/util/xovigen.py";
  meta.license = "GPL-3.0";
}
