# rm-shot: screenshots, from xochitl's framebuffer (framebuffer-spy) on
# request (xovi-message-broker)
{ mkXochitlLibrary, callPackage, fetchFromGitHub, python3, ... }:

let
  xovi = callPackage ../xovi/source.nix { };
  version = "1.2.0";
in
mkXochitlLibrary {
  pname = "rm-shot";
  inherit version;
  src = fetchFromGitHub {
    owner = "rmitchellscott";
    repo = "rm-shot";
    rev = "v${version}";
    hash = "sha256-4NsbqR3YsWw5JW3I82wKCDP6Uxwretenq96CGI2Ctr8=";
  };
  nativeBuildInputs = [ python3 ];
  buildPhase = ''
    runHook preBuild
    make rm-shot-aarch64.so CC_AARCH64="$CC" XOVI_REPO=${xovi} VERSION=v${version}
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm644 rm-shot-aarch64.so $out/rm-shot.so
    runHook postInstall
  '';
  passthru.renix.needs = [ "framebuffer-spy" "xovi-message-broker" ];
  meta.license = "GPL-3.0-or-later";
}
