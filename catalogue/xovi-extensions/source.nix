# rm-xovi-extensions: asivery's xovi extensions (qt-resource-rebuilder,
# framebuffer-spy...) and xovi's scripts (xovi-setup/)
{ fetchFromGitHub }:

fetchFromGitHub {
  owner = "asivery";
  repo = "rm-xovi-extensions";
  rev = "v19-23052026";
  fetchSubmodules = true;
  hash = "sha256-woCkn3uE/dWLIbDlwZiO6bBcCRNlGQCD5tcRepXxjdQ=";
}
