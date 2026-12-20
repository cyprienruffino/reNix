# qt-command-executor: lets QML patches run shell commands
{ callPackage, ... }:

callPackage ../xovi-extensions/qt-extension.nix { } {
  pname = "qt-command-executor";
  dir = "qt-command-executor";
  sources = [ "main.cpp" ];
  headers = [ "CommandExecutor.h" "AsyncCommandExecutor.h" ];
}
