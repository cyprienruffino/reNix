# reChords: jazz seventh chords, written with the pen
{ mkAppLoadApp, src, ... }:

mkAppLoadApp {
  inherit src;
  doCheck = true;
}
