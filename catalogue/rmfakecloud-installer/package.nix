# rmfakecloud-installer: an AppLoad app that switches the tablet between
# reMarkable's cloud and an rmfakecloud server (rmfakecloud-installer.sh),
# with rmfakecloud-proxy in its backend folder. remarkable.rmfakecloud
# installs it, with the proxy's config.
{ lib, mkAppLoadApp, callPackage, fetchFromGitHub, bash, openssl, coreutils, gnused, gnugrep, gawk, findutils, ... }:

let
  proxy = callPackage ../rmfakecloud-proxy/package.nix { };
  # appload.h, AppLoad's backend protocol
  xochitl-helpers = fetchFromGitHub {
    owner = "cyprienruffino";
    repo = "xochitl-helpers";
    rev = "66f0e1b39391c38788ea183a4c4359db2cc2ca84";
    hash = "sha256-SuO6PZZWUS+SDCvh/PdsCc7ZJQjPPEJrxzSxwsvda58=";
  };
in
mkAppLoadApp {
  pname = "rmfakecloud-installer";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./CMakeLists.txt ./manifest.json ./application.qrc ./icon.png ./backend ./ui ./rmfakecloud-installer.sh
    ];
  };

  cmakeFlags = [ "-DXOCHITL_HELPERS=${xochitl-helpers}" ];

  postInstall = ''
    install -Dm755 ${lib.getExe proxy} $out/backend/rmfakecloud-proxy
    install -Dm644 ${../../installer/lib.sh} $out/backend/lib.sh
    { echo '#!${bash}/bin/bash'; cat $src/rmfakecloud-installer.sh; } > $out/backend/rmfakecloud-installer
    substituteInPlace $out/backend/rmfakecloud-installer \
      --replace-fail @runtimePath@ ${lib.makeBinPath [ openssl coreutils gnused gnugrep gawk findutils ]} \
      --replace-fail @lib@ $out/backend/lib.sh
    chmod 755 $out/backend/rmfakecloud-installer
  '';

  passthru = { inherit proxy; };
}
