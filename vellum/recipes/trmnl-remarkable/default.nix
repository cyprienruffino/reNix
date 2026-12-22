# TRMNL's dashboard client for AppLoad (github.com/usetrmnl/trmnl-remarkable).
# Vellum's VELBUILD installs Qt with apt-get for rcc: here, the Go backend is
# built with nixpkgs' Go, and the QML resources with the tablet's Qt rcc, as
# reNix's apps are. The same files as Vellum's package.
{ lib, pkgs, target, qtPkgs, mkRecipe }:

let
  version = "2.4.0";
  src = pkgs.fetchFromGitHub {
    owner = "usetrmnl";
    repo = "trmnl-remarkable";
    rev = "v${version}";
    hash = "sha256-VUN8v9YrxsEJ8tfBYEa5icNEYpmYgAycRkXcJ1baL1c=";
  };

  backend = target.buildGoModule {
    pname = "trmnl-remarkable-backend";
    inherit version src;
    vendorHash = "sha256-ji5iUOEzo17h4nBrmb/jrnvkf4CO/WPJgN/Vcc1dK8E=";
    subPackages = [ "backend/cmd/trmnl-remarkable" ];
    env.CGO_ENABLED = 0;
    # Static, as Vellum's: nixpkgs' Go links with gcc (GO_EXTLINK_ENABLED),
    # against the store's glibc
    ldflags = [ "-s" "-w" "-linkmode=internal" "-X main.version=${version}" ];
    doCheck = false;
  };
in
mkRecipe {
  pname = "trmnl-remarkable";
  inherit version src;
  description = "TRMNL dashboard client for AppLoad: renders your TRMNL playlist on the tablet";
  homepage = "https://github.com/usetrmnl/trmnl-remarkable";
  license = lib.licenses.mit;
  # As Vellum's: not known to work on later OS versions
  depends = [ "appload" "remarkable-os>=3.26" "remarkable-os<3.28" ];

  buildPhase = ''
    runHook preBuild
    (cd app && ${qtPkgs.buildPackages.qt6.qtbase}/libexec/rcc --binary -o ../resources.rcc application.qrc)
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    app=$out/home/root/xovi/exthome/appload/trmnl-remarkable
    # (in bin/linux_arm64/ when cross-compiled)
    install -Dm755 "$(find ${backend}/bin -name trmnl-remarkable -type f)" $app/backend/entry
    install -Dm755 app/scripts/brightness_guard.sh $app/scripts/brightness_guard.sh
    install -Dm644 resources.rcc $app/resources.rcc
    install -Dm644 app/manifest.json $app/manifest.json
    install -Dm644 app/icon.png $app/icon.png
    install -Dm644 -t $out/home/root/.vellum/licenses/trmnl-remarkable LICENSE THIRD_PARTY_NOTICES.md
    runHook postInstall
  '';
}
