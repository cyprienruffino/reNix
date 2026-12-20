# framebuffer-spy: tells other extensions (AppLoad's qtfb) where xochitl's
# framebuffer is
{ mkXochitlLibrary, callPackage, python3, ... }:

let
  src = callPackage ../xovi-extensions/source.nix { };
  xovi = callPackage ../xovi/source.nix { };
in
mkXochitlLibrary {
  pname = "framebuffer-spy";
  version = "19.0.1";
  inherit src;
  sourceRoot = "${src.name}/framebuffer-spy";
  nativeBuildInputs = [ python3 ];
  makeFlags = [ "OECORE_TARGET_ARCH=aarch64" "XOVI_REPO=${xovi}" ];
  installPhase = ''
    runHook preInstall
    install -Dm644 framebuffer-spy.so $out/framebuffer-spy.so
    runHook postInstall
  '';
  meta.license = "GPL-3.0";
}
