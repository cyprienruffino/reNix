# What every tablet needs: root's home, home-manager itself, and Nix's
# single-user settings. These take over the nix.conf the installer wrote:
# Nix runs as root with no daemon, so there are no nixbld build users.
{ config, pkgs, lib, ... }:

let
  nixJson = lib.importJSON ../../nix.json;
  # What `install.sh --no-home-manager` writes, exactly: now, and before it
  # had the binary cache
  installerNixConfs = [
    ''
      build-users-group =
      experimental-features = nix-command flakes
      extra-substituters = ${nixJson.cache-url}
      extra-trusted-public-keys = ${nixJson.cache-key}
    ''
    ''
      build-users-group =
      experimental-features = nix-command flakes
    ''
  ];
in

{
  home.username = lib.mkDefault "root";
  home.homeDirectory = lib.mkDefault "/home/root";

  programs.home-manager.enable = lib.mkDefault true;

  # For reNix's activation steps: whether a path is one of home-manager's
  # links (into a generation's home-manager-files)
  home.activation.renixLib = lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
    renixIsHmLink() {
      [ -L "$1" ] && case "$(readlink "$1")" in
        /nix/store/*-home-manager-files/*) return 0 ;;
      esac
      return 1
    }
  '';

  # The installer's own nix.conf, if it left one, makes way for this one.
  # Any other nix.conf stops the switch, as home-manager's own check would:
  # it's skipped for this file (force), which is replaced below.
  xdg.configFile."nix/nix.conf".force = true;
  home.activation.renixNixConfCheck = lib.hm.dag.entryBetween [ "checkLinkTargets" ] [ "renixLib" ] ''
    renixNixConf="$HOME/.config/nix/nix.conf"
    renixInstallerNixConf() {
      [ -f "$renixNixConf" ] && [ ! -L "$renixNixConf" ] \
        && case "$(cat "$renixNixConf")" in
          ${lib.concatMapStringsSep "|" (c: lib.escapeShellArg (lib.removeSuffix "\n" c)) installerNixConfs}) true ;;
          *) false ;;
        esac
    }
    if { [ -e "$renixNixConf" ] || [ -L "$renixNixConf" ]; } \
      && ! renixIsHmLink "$renixNixConf" && ! renixInstallerNixConf; then
      errorEcho "Existing file '$renixNixConf' would be clobbered: move it away, or merge it into nix.settings"
      exit 1
    fi
  '';
  # After the checks. Until home-manager links the new nix.conf, the Nix that
  # installs the profile would see none and look for nixbld build users: it
  # gets the setting from the environment instead.
  home.activation.renixNixConf = lib.hm.dag.entryBetween [ "installPackages" "linkGeneration" ] [ "writeBoundary" ] ''
    if renixInstallerNixConf; then
      run rm "$renixNixConf"
    fi
    export NIX_CONFIG="build-users-group ="$'\n'"''${NIX_CONFIG:-}"
  '';

  nix = {
    # Only checks the generated nix.conf: the tablet runs the Nix the
    # installer put in its profile (nix.json's version, newer than nixpkgs'
    # and needed for content-addressed paths), which home-manager leaves alone
    package = lib.mkDefault pkgs.nix;
    settings = {
      build-users-group = "";
      # ca-derivations: reNix's packages are content-addressed, so a PC can
      # publish its cross builds of them (deploy/)
      experimental-features = [ "nix-command" "flakes" "ca-derivations" ];
      # reNix's binary cache: what CI builds of reNix's packages and the
      # apps' (nix.json)
      extra-substituters = [ nixJson.cache-url ];
      extra-trusted-public-keys = [ nixJson.cache-key ];
    };
    # The PCs that publish builds for this tablet, and their build trace
    # entries, as renix-deploy records them (absent before a first deploy)
    extraOptions = ''
      !include ${config.home.homeDirectory}/.local/state/renix/nix.conf
    '';
  };
}
