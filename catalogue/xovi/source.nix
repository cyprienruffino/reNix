# xovi's source: for xovi.so, and for xovigen.py (util/), which writes the
# glue code of every xovi extension from its .xovi file
{ fetchFromGitHub }:

fetchFromGitHub {
  owner = "asivery";
  repo = "xovi";
  rev = "v0.3.3";
  hash = "sha256-V+kydTDvxKQUC9dEA86cUG7WxSr66L6zwHy9LAWeOfU=";
}
