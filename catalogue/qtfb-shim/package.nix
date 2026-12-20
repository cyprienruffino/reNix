# AppLoad's qtfb shims: preloaded into apps AppLoad runs that draw to the
# framebuffer themselves, to draw in AppLoad's windows instead, as
# ~/shims/qtfb-shim.so and qtfb-shim-32bit.so (for apps built expecting
# the 32-bit framebuffer's fixed info). From AppLoad's source.
{ mkXochitlLibrary, callPackage, cmake, ... }:

let
  appload = callPackage ../appload/source.nix { };
in
mkXochitlLibrary {
  pname = "qtfb-shim";
  version = "0.6.0";
  # (shim/src/qtfb-client links to backends/)
  src = appload;
  nativeBuildInputs = [ cmake ];
  cmakeDir = "../shim";
  installPhase = ''
    runHook preInstall
    install -Dm644 -t $out qtfb-shim.so qtfb-shim-32bit.so
    runHook postInstall
  '';
  meta.license = "GPL-3.0";
}
