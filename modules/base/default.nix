# What every tablet needs: root's home, home-manager itself, Nix itself and
# its single-user settings. These take over the nix.conf the installer wrote:
# Nix runs as root with no daemon, so there are no nixbld build users.
{ config, lib, ... }:

let
  nixJson = lib.importJSON ../../nix.json;
  # Nix itself: the build the installer's tarball holds (nix.json), from
  # cache.nixos.org, by its store path. Evaluating it costs nothing, where
  # evaluating Nix's own flake takes minutes on a tablet; it takes the
  # fetch-closure experimental feature.
  # As a package: fetchClosure gives a bare store path, and home-manager
  # reads nix.package's version.
  renixNix = lib.fix (self: {
    type = "derivation";
    name = "nix-${nixJson.version}";
    inherit (nixJson) version;
    outPath = builtins.fetchClosure {
      fromStore = "https://cache.nixos.org";
      fromPath = nixJson.aarch64-linux-store-path;
      inputAddressed = true;
    };
    outputs = [ "out" ];
    outputName = "out";
    out = self;
    meta.mainProgram = "nix";
  });
  # What `install.sh --no-home-manager` writes, exactly: now, and before it
  # had the binary cache and fetch-closure
  installerNixConfs = [
    ''
      build-users-group =
      experimental-features = nix-command flakes fetch-closure
      extra-substituters = ${nixJson.cache-url}
      extra-trusted-public-keys = ${nixJson.cache-key}
    ''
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
  forced = lib.mkOption { type = lib.types.attrsOf (lib.types.submodule { force = lib.mkDefault true; }); };
in

{
  options.remarkable.keepGenerations = lib.mkOption {
    type = lib.types.ints.positive;
    default = 3;
    description = ''
      How many home-manager generations (and of the profile's) a switch
      keeps, the current one included: older ones become garbage, which Nix
      collects when space runs low (nix.settings.min-free) or with
      `renix-deploy --gc`. A rollback past them re-downloads its packages.
    '';
  };

  # Every file home-manager links replaces what's there: a file put there by
  # other means (by hand, by an installer) is moved aside first, to
  # ~/.local/state/renix/replaced/, never deleted (home-manager's own check
  # would stop the switch instead)
  options.home.file = forced;
  options.xdg.configFile = forced;
  options.xdg.dataFile = forced;
  options.xdg.stateFile = forced;
  options.xdg.cacheFile = forced;

  config = {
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

    # After the checks, before the links
    home.activation.renixReplace = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
      for path in ${lib.escapeShellArgs (lib.mapAttrsToList (_: file: file.target)
          (lib.filterAttrs (_: file: file.enable) config.home.file))}; do
        file="$HOME/$path"
        if { [ -f "$file" ] || [ -L "$file" ]; } && ! renixIsHmLink "$file"; then
          aside="$HOME/.local/state/renix/replaced/$path-$(date +%Y%m%d-%H%M%S)"
          noteEcho "Moving the existing $file aside, to $aside"
          run mkdir -p "$(dirname "$aside")"
          run mv "$file" "$aside"
        fi
      done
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

    # Nix is one of home-manager's packages: the installer put it in the
    # profile on its own, which home-manager's packages, Nix included, would
    # collide with. That one makes way in two steps, so the profile always
    # has a nix: lowered below home-manager's packages, then removed once
    # they're in. (Activation runs nix.package's own commands.)
    home.packages = [ config.nix.package ];
    home.activation.renixAdoptNix = lib.hm.dag.entryBetween [ "installPackages" ] [ "writeBoundary" ] ''
      if nix-env -q 2>/dev/null | grep -qx 'nix-[0-9].*'; then
        run nix-env $VERBOSE_ARG --set-flag priority 10 nix
      fi
    '';
    home.activation.renixAdoptedNix = lib.hm.dag.entryAfter [ "installPackages" ] ''
      if nix-env -q 2>/dev/null | grep -qx 'nix-[0-9].*'; then
        noteEcho "Nix is now one of home-manager's packages: removing the installer's"
        run nix-env $VERBOSE_ARG -e nix
      fi
    '';

    # Only the last generations stay roots: deleting the others is instant,
    # collecting them is left to Nix (min-free) or renix-deploy --gc
    home.activation.renixExpireGenerations = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      for profile in "$genProfilePath" "$(readlink "$HOME/.nix-profile")"; do
        if [ -e "$profile" ]; then
          run nix-env $VERBOSE_ARG --profile "$profile" \
            --delete-generations +${toString config.remarkable.keepGenerations}
        fi
      done
    '';

    nix = {
      # nix.json's version, newer than nixpkgs' and needed for
      # content-addressed paths. Updating reNix updates it.
      package = lib.mkDefault renixNix;
      settings = {
        build-users-group = "";
        # ca-derivations: reNix's packages are content-addressed, so a PC can
        # publish its cross builds of them (deploy/)
        # fetch-closure: Nix itself (above)
        experimental-features = [ "nix-command" "flakes" "ca-derivations" "fetch-closure" ];
        # reNix's binary cache: what CI builds of reNix's packages and the
        # apps' (nix.json)
        extra-substituters = [ nixJson.cache-url ];
        extra-trusted-public-keys = [ nixJson.cache-key ];
        # Garbage collection: when a build or download leaves less than 3 GiB
        # free on /home (shared with the documents), Nix collects until 6 GiB
        # are. No timer: the tablets run no user systemd session
        min-free = lib.mkDefault (3 * 1024 * 1024 * 1024);
        max-free = lib.mkDefault (6 * 1024 * 1024 * 1024);
      };
      # The PCs that publish builds for this tablet, and their build trace
      # entries, as renix-deploy records them (absent before a first deploy)
      extraOptions = ''
        !include ${config.home.homeDirectory}/.local/state/renix/nix.conf
      '';
    };
  };
}
