# The tablet's locale: its time zone and keyboard layout.
#
#   remarkable.localeSettings.enable = true;
#
# This installs the locale-settings AppLoad app
# (https://github.com/cyprienruffino/locale-settings). A switch never
# changes the settings: the app does, when you tap it, as the time zone is
# outside /home (/etc/localtime, on the root filesystem). An OS update
# resets it: the app then offers to set it again.
{ config, lib, renix, ... }:

{
  options.remarkable.localeSettings.enable =
    lib.mkEnableOption "the locale-settings app, for the tablet's time zone and keyboard layout";

  config = lib.mkIf config.remarkable.localeSettings.enable {
    remarkable.packages.locale-settings = renix.renixPackages.locale-settings;
    remarkable.appload.apps.locale-settings.package =
      config.remarkable.packages.locale-settings.package;
  };
}
