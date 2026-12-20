# bluetooth-settings: a Bluetooth page in xochitl's settings (a QML patch,
# for qt-resource-rebuilder, with its own compiled QML). Its source isn't
# published: these are its release's files (the .qmd is text).
{ runCommand, fetchurl, ... }:

let
  version = "0.2.1";
  release = "https://github.com/rmitchellscott/xovi-bluetoothsettings/releases/download/v${version}";
  qmd = fetchurl { url = "${release}/bluetoothSettings.qmd"; hash = "sha256-3AjARc+WmVFtQqYFe0K3Y62tYCn2zk7kkGcn/t4ylZU="; };
  rcc = fetchurl { url = "${release}/bluetooth.rcc"; hash = "sha256-qir1bpQWUo2aXsk+klDYE8BvlDxI48ovHOLZ8Vs/NXw="; };
in
runCommand "bluetooth-settings-${version}" {
  passthru.renix = {
    patches = [ "bluetoothSettings.qmd" "bluetooth.rcc" ];
    needs = [ "qt-resource-rebuilder" "qt-command-executor" ];
    os = "3.29";
  };
  meta.license = "GPL-3.0-only";
} ''
  install -Dm644 ${qmd} $out/bluetoothSettings.qmd
  install -Dm644 ${rcc} $out/bluetooth.rcc
''
