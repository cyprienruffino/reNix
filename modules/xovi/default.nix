# xovi, its extensions and QML patches, from reNix's catalogue (catalogue/)
# or their own sources:
#
#   remarkable.xovi.enable = true;                    # xovi, ~/xovi/start...
#   remarkable.xovi.extensions.appload = { };         # from the catalogue
#   remarkable.xovi.extensions.xochitl-helpers.src = inputs.xochitl-helpers;  # its source
#   remarkable.xovi.extensions.other.package = <a package>;    # $out/other.so
#   remarkable.xovi.patches = [ "ghostbuster" ];      # QML patches
#   remarkable.xovi.tripletap.enable = true;          # power button x3 starts xovi
#
# Extensions are linked into ~/xovi/extensions.d/<name>.so. reNix builds an
# extension from its source's package.nix (remarkable.packages), with
# mkXoviExtension, and the catalogue's with their recipes; reNix's CI caches
# the catalogue.
#
# xovi loads extensions when xochitl starts: after a switch that changes
# them, run ~/xovi/start (it restarts xochitl, closing what's open). A file
# installed by other means (by hand, Vellum) is moved aside to
# ~/.local/state/renix/replaced/ first, never deleted.
{ config, lib, pkgs, renix, ... }:

let
  registry = config.remarkable.packages;
  catalogue = renix.renixPackages;
  cfg = config.remarkable.xovi;
  enabled = lib.filterAttrs (_: ext: ext.enable) cfg.extensions;
  has = name: enabled ? ${name};
  pkg = name: registry.${name}.package;

  # What the catalogue gives, by name: what's used of it goes into
  # remarkable.packages, under its catalogue name (as CI builds it)
  fromCatalogue = lib.unique (
    lib.optionals cfg.enable [ "xovi" "xovi-scripts" ]
    ++ lib.attrNames (lib.filterAttrs (name: ext: ext.src == null && catalogue ? ${name}) enabled)
    ++ lib.optional (has "appload") "qtfb-shim"
    ++ cfg.patches
    ++ lib.optional cfg.tripletap.enable "tripletap");

  # Files under ~, by path: the package file each is linked to
  files =
    lib.optionalAttrs cfg.enable ({
      "xovi/xovi.so" = "${pkg "xovi"}/xovi.so";
      "xovi/start" = "${pkg "xovi-scripts"}/start";
      "xovi/stock" = "${pkg "xovi-scripts"}/stock";
      "xovi/debug" = "${pkg "xovi-scripts"}/debug";
    } // lib.optionalAttrs (has "qt-resource-rebuilder") {
      "xovi/rebuild_hashtable" = "${pkg "xovi-scripts"}/rebuild_hashtable";
      "xovi/services/xochitl.service/qt-resource-rebuilder.conf" = "${pkg "xovi-scripts"}/services/xochitl.service/qt-resource-rebuilder.conf";
      "xovi/scripts/debug/qt-resource-rebuilder.sh" = "${pkg "xovi-scripts"}/scripts/debug/qt-resource-rebuilder.sh";
    })
    // lib.mapAttrs' (name: ext: lib.nameValuePair "xovi/extensions.d/${name}.so" "${ext.package}/${name}.so") enabled
    // lib.optionalAttrs (has "appload") {
      "shims/qtfb-shim.so" = "${pkg "qtfb-shim"}/qtfb-shim.so";
      "shims/qtfb-shim-32bit.so" = "${pkg "qtfb-shim"}/qtfb-shim-32bit.so";
    }
    // lib.listToAttrs (lib.concatMap (patch: map (file:
      lib.nameValuePair "xovi/exthome/qt-resource-rebuilder/${file}" "${pkg patch}/${file}")
      (pkg patch).passthru.renix.patches) cfg.patches)
    // lib.optionalAttrs cfg.tripletap.enable (lib.listToAttrs (map (file:
      lib.nameValuePair "xovi-tripletap/${file}" "${pkg "tripletap"}/${file}") tripletapFiles));
  tripletapFiles = [
    "main.sh" "enable.sh" "uninstall.sh" "version-switcher.sh" "init-version-switching.sh"
    "prepare-new-version.sh" "disable-version-switching.sh" "press-and-hold.sh"
    "migrate-to-config.sh" "config.default" "version.txt"
  ];
  extensionFiles = lib.filter (lib.hasPrefix "xovi/extensions.d/") (lib.attrNames files);

  # What each catalogue package needs (passthru.renix.needs)
  needs = name: (pkg name).passthru.renix.needs or [ ];
  # The OS version a QML patch was written for
  patchOs = name: (pkg name).passthru.renix.os or null;

  state = "$HOME/.local/state/renix";
in
{
  options.remarkable.xovi = {
    enable = lib.mkEnableOption "xovi: ~/xovi/xovi.so, its scripts (start, stock, debug) and folders";

    extensions = lib.mkOption {
      description = "xovi extensions, by name: from the catalogue, their src, or a package";
      default = { };
      type = lib.types.attrsOf (lib.types.submodule ({ name, config, ... }: {
        options = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Whether to install this extension";
          };
          src = lib.mkOption {
            type = lib.types.raw;
            default = null;
            example = lib.literalExpression "inputs.xochitl-helpers";
            description = "The extension's source (a flake input, a path), with a package.nix. Unset: the catalogue's";
          };
          package = lib.mkOption {
            type = lib.types.package;
            default =
              if config.src != null || catalogue ? ${name} then registry.${name}.package
              else throw "remarkable.xovi.extensions.${name}: not in reNix's catalogue: set its src (or package)";
            defaultText = lib.literalMD "reNix's build of src, or the catalogue's";
            description = "A package with the extension as $out/<name>.so";
          };
        };
      }));
    };

    patches = lib.mkOption {
      type = lib.types.listOf (lib.types.enum (lib.attrNames catalogue));
      default = [ ];
      example = [ "ghostbuster" ];
      description = ''
        QML patches from the catalogue, for qt-resource-rebuilder, in
        ~/xovi/exthome/qt-resource-rebuilder. Each was written for one OS
        version: a switch warns on another.
      '';
    };

    tripletap.enable = lib.mkEnableOption ''
      tripletap: pressing the power button three times runs ~/xovi/start.
      Its boot unit is on the root filesystem: reNix's installer puts it
      there (again after an OS update); a switch warns when it's missing'';
  };

  config = lib.mkMerge [
    {
      remarkable.packages =
        lib.mapAttrs (name: ext: { inherit (ext) src; recipe = renix.lib.xoviRecipe name ext.src; })
          (lib.filterAttrs (_: ext: ext.src != null) enabled)
        // lib.genAttrs fromCatalogue (name: catalogue.${name});
    }

    (lib.mkIf (files != { }) {
      assertions =
        [{
          assertion = enabled == { } || cfg.enable;
          message = "remarkable.xovi.extensions needs xovi: set remarkable.xovi.enable";
        }]
        ++ lib.concatMap (name: map (need: {
          assertion = has need;
          message = "${name} needs the xovi extension ${need}: add remarkable.xovi.extensions.${need}";
        }) (needs name)) (lib.filter (name: catalogue ? ${name}) (lib.attrNames enabled ++ cfg.patches))
        ++ map (patch: {
          assertion = (pkg patch).passthru.renix ? patches;
          message = "remarkable.xovi.patches: ${patch} isn't a QML patch";
        }) cfg.patches
        ++ [{
          assertion = cfg.patches == [ ] || has "qt-resource-rebuilder";
          message = "remarkable.xovi.patches need qt-resource-rebuilder: add remarkable.xovi.extensions.qt-resource-rebuilder";
        }
        {
          assertion = !cfg.tripletap.enable || cfg.enable;
          message = "remarkable.xovi.tripletap needs xovi: set remarkable.xovi.enable";
        }];

      home.file = lib.mapAttrs (path: source: {
        inherit source;
        force = true; # what's there is moved aside below
      } // lib.optionalAttrs (lib.elem path extensionFiles || lib.hasPrefix "xovi/exthome/" path) {
        onChange = ''noteEcho "xovi: ${path} changed: run ~/xovi/start to load it (restarts xochitl)"'';
      }) files;

      # After the checks, before the links (as AppLoad apps)
      home.activation.renixXoviReplace = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
        for path in ${lib.escapeShellArgs (lib.attrNames files)}; do
          file="$HOME/$path"
          if { [ -e "$file" ] || [ -L "$file" ]; } && ! renixIsHmLink "$file"; then
            aside="${state}/replaced/$path-$(date +%Y%m%d-%H%M%S)"
            noteEcho "Moving the existing $file aside, to $aside"
            run mkdir -p "$(dirname "$aside")"
            run mv "$file" "$aside"
          fi
        done
      '';
    })

    (lib.mkIf cfg.enable {
      # xovi's folders: start and stock run every script in scripts/*, and
      # copy services/<unit>/ into the unit's drop-ins
      home.activation.renixXoviFolders = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        for dir in extensions.d exthome scripts/debug scripts/pre-start scripts/post-start \
            scripts/pre-stock scripts/post-stock services/xochitl.service; do
          run mkdir -p "$HOME/xovi/$dir"
        done
        for link in extensions.d exthome; do
          [ -L "$HOME/xovi/services/xochitl.service/$link" ] \
            || run ln -s "/home/root/xovi/$link" "$HOME/xovi/services/xochitl.service/$link"
        done
      '';
    })

    (lib.mkIf (has "qt-resource-rebuilder") {
      # The hashtab of xochitl's QML, which qt-resource-rebuilder needs, is
      # built by ~/xovi/rebuild_hashtable (it restarts xochitl): flagged when
      # it's missing, or older than the OS
      home.activation.renixXoviHashtab = lib.hm.dag.entryAfter [ "renixXoviFolders" ] ''
        renixOsVersion() {
          (grep 'RELEASE_VERSION=' /usr/share/remarkable/update.conf 2>/dev/null \
            || grep 'IMG_VERSION=' /etc/os-release 2>/dev/null) | head -n 1 | sed 's/.*=//;s/"//g'
        }
        hashtab="$HOME/xovi/exthome/qt-resource-rebuilder/hashtab"
        seen="${state}/hashtab-os"
        os=$(renixOsVersion)
        run mkdir -p "$HOME/xovi/exthome/qt-resource-rebuilder" "${state}"
        if [ ! -f "$hashtab" ]; then
          warnEcho "qt-resource-rebuilder has no hashtab: run ~/xovi/rebuild_hashtable (restarts xochitl)"
        elif [ ! -f "$seen" ] || [ "$hashtab" -nt "$seen" ]; then
          # A hashtab made since the last switch: for this OS
          run sh -c "echo '$os' > '$seen'"
        elif [ "$(cat "$seen")" != "$os" ]; then
          warnEcho "The OS is $os, but qt-resource-rebuilder's hashtab is from $(cat "$seen"): run ~/xovi/rebuild_hashtable (restarts xochitl)"
        fi
        ${lib.concatMapStrings (patch: lib.optionalString (patchOs patch != null) ''
          case "$os" in
            ${patchOs patch}|${patchOs patch}.*) ;;
            *) warnEcho "The QML patch ${patch} was written for OS ${patchOs patch}, and this is $os: it may not apply" ;;
          esac
        '') cfg.patches}
      '';
    })

    (lib.mkIf cfg.tripletap.enable {
      # The boot unit, for reNix's installer to put on the root filesystem
      home.file.".local/share/renix/boot-units/xovi-tripletap.service".source =
        "${pkg "tripletap"}/xovi-tripletap.service";
      home.activation.renixTripletapUnit = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        if [ "$(md5sum < "${pkg "tripletap"}/xovi-tripletap.service")" != "$(md5sum < /etc/systemd/system/xovi-tripletap.service 2>/dev/null)" ] \
          || [ ! -L /etc/systemd/system/multi-user.target.wants/xovi-tripletap.service ]; then
          warnEcho "tripletap's boot unit is missing or out of date (after an OS update?): re-run reNix's installer"
        fi
      '';
    })
  ];
}
