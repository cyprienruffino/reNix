# quicksettings-clock-serif: a clock in the quick settings menu, with a
# 12h/24h toggle and a choice of font (a QML patch, for qt-resource-rebuilder)
{ runCommand, fetchFromGitHub, ... }:

let
  src = fetchFromGitHub {
    owner = "rmitchellscott";
    repo = "xovi-qmd-extensions";
    rev = "2660d1f2b654cd1b9433d34981f54bef72347b7d";
    hash = "sha256-+6YdVtWHLUrculDGNkYYGzf2MLpoq2cZ3Krz73wlN2k=";
  };
in
runCommand "quicksettings-clock-serif-1.1.0" {
  passthru.renix = {
    patches = [ "quickSettingsClockSerif.qmd" ];
    needs = [ "qt-resource-rebuilder" ];
    os = "3.29";
  };
  meta.license = "GPL-3.0-only";
} ''
  install -Dm644 ${src}/3.29/quickSettingsClockSerif.qmd $out/quickSettingsClockSerif.qmd
''
