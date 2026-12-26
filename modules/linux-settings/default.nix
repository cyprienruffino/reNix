# The tablet's Linux settings: its time zone and keyboard layout.
#
#   remarkable.linuxSettings.enable = true;
#
# This installs the linux-settings AppLoad app
# (https://github.com/cyprienruffino/linux-settings). A switch never
# changes the settings: the app does, when you tap it, as the time zone is
# outside /home (/etc/localtime, on the root filesystem). An OS update
# resets it: the app then offers to set it again.
{ config, lib, renix, ... }:

{
  options.remarkable.linuxSettings.enable =
    lib.mkEnableOption "the linux-settings app, for the tablet's time zone and keyboard layout";

  config = lib.mkIf config.remarkable.linuxSettings.enable {
    remarkable.packages.linux-settings = renix.renixPackages.linux-settings;
    remarkable.appload.apps.linux-settings.package =
      config.remarkable.packages.linux-settings.package;
  };
}
