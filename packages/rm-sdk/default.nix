# rm-sdk: a xovi extension adding helpers to xochitl's QML (import RmSdk),
# among them native ink through xochitl's own pen surface, for our apps
{ mkXoviExtension, ... }:

mkXoviExtension {
  pname = "rm-sdk";
  version = "0.4.0";
  src = ./src;
}
