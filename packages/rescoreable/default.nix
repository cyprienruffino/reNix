# reScoreable: sheet music and chord grids, written with the pen. Its
# backend renders scores with Qt (offscreen): here it brings its own Qt,
# rather than linking against the tablet's (the RM_TABLET build).
{ mkAppLoadApp, src, qt6, ... }:

mkAppLoadApp {
  inherit src;
  buildInputs = [ qt6.qtbase qt6.qtsvg ];
  dontWrapQtApps = true; # AppLoad starts backend/entry itself; Qt's own plugins suffice
}
