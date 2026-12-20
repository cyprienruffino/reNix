# tripletap: starts xovi when the power button is pressed three times, as
# ~/xovi-tripletap (its scripts) and a boot unit running its main.sh. Its
# evtest is nixpkgs' (it ships a prebuilt one). Its config
# (~/xovi-tripletap/config) stays the user's.
{ stdenvNoCC, fetchFromGitHub, evtest, ... }:

stdenvNoCC.mkDerivation rec {
  pname = "tripletap";
  version = "1.1.1";
  src = fetchFromGitHub {
    owner = "rmitchellscott";
    repo = "xovi-tripletap";
    rev = "v${version}";
    hash = "sha256-rkXh8damlWeWBniEuqeUg91+2iXhO+DySVa83YBt0/8=";
  };
  dontBuild = true;
  # The scripts run with the tablet's bash, as upstream's do
  dontPatchShebangs = true;
  installPhase = ''
    runHook preInstall
    for script in main.sh enable.sh uninstall.sh version-switcher.sh init-version-switching.sh \
        prepare-new-version.sh disable-version-switching.sh press-and-hold.sh migrate-to-config.sh; do
      install -Dm755 $script $out/$script
    done
    install -Dm644 config.default $out/config.default
    install -Dm644 xovi-tripletap.service $out/xovi-tripletap.service
    echo ${version} > $out/version.txt
    substituteInPlace $out/main.sh $out/press-and-hold.sh \
      --replace-fail 'EVTEST_PATH="/home/root/xovi-tripletap/evtest"' 'EVTEST_PATH="${evtest}/bin/evtest"'
    runHook postInstall
  '';
  meta.license = "GPL-3.0-only";
}
