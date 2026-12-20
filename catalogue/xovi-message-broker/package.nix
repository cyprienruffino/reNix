# xovi-message-broker: messages between xovi extensions and QML
{ callPackage, ... }:

callPackage ../xovi-extensions/qt-extension.nix { } {
  pname = "xovi-message-broker";
  dir = "xovi-message-broker";
  sources = [ "src/main.cpp" "src/pipes.cpp" "src/messagebroker.cpp" ];
  headers = [ "src/XoviMessageBroker.h" ];
  xoviFile = "xovi-message-broker.xovi";
}
