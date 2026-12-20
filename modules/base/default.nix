# What every tablet needs: root's home, home-manager itself, and Nix's
# single-user settings. These take over the nix.conf the installer wrote:
# Nix runs as root with no daemon, so there are no nixbld build users.
{ pkgs, lib, ... }:

let
  # What `install.sh --no-home-manager` writes, exactly
  installerNixConf = ''
    build-users-group =
    experimental-features = nix-command flakes
  '';
in

{
  home.username = lib.mkDefault "root";
  home.homeDirectory = lib.mkDefault "/home/root";

  programs.home-manager.enable = lib.mkDefault true;

  # The installer's own nix.conf, if it left one, makes way for this one.
  # Until home-manager links the new one, the Nix that installs the profile
  # would see no nix.conf and look for nixbld build users: it gets the
  # setting from the environment instead.
  home.activation.renixNixConf = lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
    conf="$HOME/.config/nix/nix.conf"
    if [ -f "$conf" ] && [ ! -L "$conf" ] \
      && [ "$(cat "$conf")" = ${lib.escapeShellArg (lib.removeSuffix "\n" installerNixConf)} ]; then
      run rm "$conf"
    fi
    export NIX_CONFIG="build-users-group ="$'\n'"''${NIX_CONFIG:-}"
  '';

  nix = {
    package = lib.mkDefault pkgs.nix;
    settings = {
      build-users-group = "";
      experimental-features = [ "nix-command" "flakes" ];
    };
  };
}
