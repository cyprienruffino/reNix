# ghostbuster: a 5-finger gesture that clears the e-ink screen's ghosting
# (a QML patch, for qt-resource-rebuilder)
{ runCommand, fetchFromGitHub, ... }:

let
  src = fetchFromGitHub {
    owner = "rmitchellscott";
    repo = "xovi-qmd-extensions";
    rev = "84bf9eb8629d09ddd523a7895fde9d86208c7035";
    hash = "sha256-N+V9urNLy1B4XNYDGLo0ghlaL5J4zTW/Q4BYN/QnuFw=";
  };
in
runCommand "ghostbuster-1.0.1" {
  passthru.renix = {
    patches = [ "ghostbuster.qmd" ];
    needs = [ "qt-resource-rebuilder" ];
    os = "3.29";
  };
  meta.license = "GPL-3.0-only";
} ''
  install -Dm644 ${src}/3.29/ghostbuster.qmd $out/ghostbuster.qmd
''
