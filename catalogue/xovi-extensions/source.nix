# rm-xovi-extensions: asivery's xovi extensions (reNix builds
# qt-resource-rebuilder) and xovi's scripts (xovi-setup/)
{ fetchFromGitHub }:

fetchFromGitHub {
  owner = "asivery";
  repo = "rm-xovi-extensions";
  rev = "v19-23052026";
  fetchSubmodules = true;
  hash = "sha256-woCkn3uE/dWLIbDlwZiO6bBcCRNlGQCD5tcRepXxjdQ=";
}
