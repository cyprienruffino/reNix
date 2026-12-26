# The tablet's locale: its time zone and keyboard layout.
#
#   remarkable.localeSettings = {
#     enable = true;
#     timezone = "Europe/Paris";   # optional
#     keyboardLayout = "fr_FR";    # optional
#   };
#
# This installs the locale-settings AppLoad app
# (https://github.com/cyprienruffino/locale-settings), and its config file,
# with what's declared here: the app then shows it and can't change it.
# Undeclared settings are set from the app.
#
# A switch sets the keyboard layout (xochitl's InputLocale, in /home). It
# never writes the time zone, which is outside /home (/etc/localtime, on the
# root filesystem): it warns when the tablet's isn't the one declared, and
# the app applies it when tapped. An OS update resets it to UTC.
{ config, lib, renix, ... }:

let
  cfg = config.remarkable.localeSettings;
  app = config.remarkable.packages.locale-settings.package;
  script = "${app}/backend/locale-settings";
  # xochitl's layouts (its display plugin's InputLocale values)
  keyboardLayouts = [ "en_US" "en_UK" "fr_FR" "de_DE" "it_IT" "es_ES" "no_DK" "no_NO" "no_SV" ];
in
{
  options.remarkable.localeSettings = {
    enable = lib.mkEnableOption "the locale-settings app, for the tablet's time zone and keyboard layout";
    timezone = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)*");
      default = null;
      example = "Europe/Paris";
      description = ''
        The time zone: a zone below /usr/share/zoneinfo on the tablet. A
        switch warns while the tablet's isn't this one; the app applies it.
        null: set it from the app
      '';
    };
    keyboardLayout = lib.mkOption {
      type = lib.types.nullOr (lib.types.enum (keyboardLayouts ++ [ "auto" ]));
      default = null;
      example = "fr_FR";
      description = ''
        The layout of keyboards plugged in or paired, and of the Type Folio:
        en_US, en_UK, fr_FR, de_DE, it_IT, es_ES, no_DK (Danish), no_NO
        (Norwegian), no_SV (Swedish and Finnish), or auto (the Type Folio's
        language, else en_US). A switch sets it. null: set it from the app
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    remarkable.packages.locale-settings = renix.renixPackages.locale-settings;
    remarkable.appload.apps.locale-settings.package = app;

    home.file.".config/locale-settings/config".text =
      lib.optionalString (cfg.timezone != null) "timezone=${cfg.timezone}\n"
      + lib.optionalString (cfg.keyboardLayout != null) "keyboard=${cfg.keyboardLayout}\n";

    home.activation.renixLocaleSettings = lib.mkIf (cfg.timezone != null || cfg.keyboardLayout != null)
      (lib.hm.dag.entryAfter [ "linkGeneration" ] (
        lib.optionalString (cfg.keyboardLayout != null) ''
          run ${script} keyboard ${cfg.keyboardLayout} >/dev/null \
            || warnEcho "locale-settings: couldn't set the keyboard layout to ${cfg.keyboardLayout}"
        ''
        + lib.optionalString (cfg.timezone != null) ''
          renixZone=$(readlink /etc/localtime 2>/dev/null || echo UTC)
          if [ "''${renixZone#*zoneinfo/}" != ${lib.escapeShellArg cfg.timezone} ]; then
            if [ -f /usr/share/zoneinfo/${lib.escapeShellArg cfg.timezone} ]; then
              warnEcho "The time zone is ''${renixZone#*zoneinfo/}, not ${cfg.timezone}: open Locale settings in AppLoad, and tap Set ${cfg.timezone}"
            else
              warnEcho "remarkable.localeSettings.timezone: the tablet has no time zone ${cfg.timezone}"
            fi
          fi
        ''
      ));
  };
}
