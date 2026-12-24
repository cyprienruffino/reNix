# Vellum's packages, built from their own recipes (lib/vellum):
#
#   remarkable.vellum.packages = [ "rm-shot" "ghostbuster" ];
#
# Their dependencies that are Vellum packages too come along. What reNix
# provides itself (xovi and its scripts, AppLoad, qt-resource-rebuilder,
# rmfakecloud-proxy) is
# never taken from Vellum: a package that needs it gets reNix's, which must
# be enabled where it's configured (remarkable.xovi...). Nothing is placed
# twice: a switch refuses Vellum's packages of what reNix provides,
# packages that conflict, and files the rest of the configuration places.
#
# Their files are linked into /home/root, and their hooks run as Vellum would run them:
# pre/postinstall for new packages, pre/postupgrade for changed ones, and
# pre/postdeinstall (from the previous generation) for removed ones. Their
# systemd units go to ~/.local/share/renix/boot-units, which reNix's
# installer puts on the root filesystem; a switch warns when one is missing,
# and when the OS is outside a package's range (remarkable-os>=...).
#
# Not supported yet: packages that compile (build()), and packages with
# other files outside /home/root, which are refused.
{ config, lib, pkgs, renix, ... }:

let
  cfg = config.remarkable.vellum;
  available = renix.lib.vellumPackagesFor pkgs;

  # Vellum's packages of what reNix provides, each with reNix's package in
  # its place, and how a configuration enables it
  renixProvides = {
    xovi = { package = "xovi"; enable = "remarkable.xovi.enable = true"; };
    # xovi's start, stock and debug scripts, and its folders
    xovi-extensions = { package = "xovi-scripts"; enable = "remarkable.xovi.enable = true"; };
    appload = { package = "appload"; enable = "remarkable.xovi.extensions.appload = { }"; };
    qt-resource-rebuilder = { package = "qt-resource-rebuilder"; enable = "remarkable.xovi.extensions.qt-resource-rebuilder = { }"; };
    # Vellum's ships rmfakecloud-proxy's own installer, which unmounts /etc
    rmfakecloud-proxy = { package = "rmfakecloud-installer"; enable = "remarkable.rmfakecloud = { enable = true; url = ...; }"; };
  };

  dependsOf = name: available.${name}.passthru.vellum.depends;
  # "xovi>=0.3.2-r1" -> "xovi"; conflicts ("!...") and virtuals are skipped
  depName = dep: lib.head (builtins.match "([^<>=~]+).*" dep);
  depNames = name: map depName (lib.filter (d: !lib.hasPrefix "!" d) (dependsOf name));
  depsOf = name: lib.filter (n: available ? ${n} && !(renixProvides ? ${n})) (depNames name);
  # "!ghostbuster": a package it can't be installed with (versioned
  # conflicts, "!x<18", aren't checked)
  conflictsOf = name: map (d: lib.removePrefix "!" d)
    (lib.filter (d: builtins.match "![^<>=~]+" d != null) (dependsOf name));
  # remarkable-os>=3.28, remarkable-os<3.30: { op; version; }
  osRangeOf = name: lib.concatMap (d:
    let m = builtins.match "remarkable-os(>=|<=|>|<|=)(.+)" d; in
    lib.optional (m != null) { op = lib.elemAt m 0; version = lib.elemAt m 1; }) (dependsOf name);

  get = name:
    if renixProvides ? ${name} then throw "remarkable.vellum.packages: ${name} comes from reNix, not Vellum: set ${renixProvides.${name}.enable}"
    else available.${name} or (throw "reNix: no Vellum package named ${name} (or it isn't supported yet)");
  selected = map (e: e.key) (builtins.genericClosure {
    startSet = map (name: { key = name; }) cfg.packages;
    operator = e: map (name: { key = name; }) (depsOf (get e.key).pname);
  });
  packages = lib.genAttrs selected get;

  # What the rest of the configuration places under ~ (whole folders it
  # links as one aren't looked into)
  otherFiles = lib.concatMap (f: lib.optional (f.enable && f.target != "." && !f.recursive) f.target)
    (lib.attrValues config.home.file);

  # Their files, merged into one tree mirroring /home/root
  tree = pkgs.runCommand "renix-vellum-tree" {
    otherFiles = lib.concatMapStrings (f: "${f}\n") otherFiles;
    passAsFile = [ "otherFiles" ];
  } ''
    mkdir -p $out
    ${lib.concatMapStrings (p: ''
      if [ -s ${p}/share/renix/vellum/outside ]; then
        echo "Vellum package ${p.pname} installs outside /home/root, which reNix doesn't support yet:" >&2
        cat ${p}/share/renix/vellum/outside >&2
        exit 1
      fi
      if [ -d ${p}/home/root ]; then
        cp -rs --no-preserve=mode ${p}/home/root/. $out/ \
          || { echo "Vellum package ${p.pname} has files another selected Vellum package has too" >&2; exit 1; }
      fi
    '') (lib.attrValues packages)}
    clash=
    while IFS= read -r file; do
      if [ -n "$file" ] && [ -e "$out/$file" ] && [ ! -d "$out/$file" ]; then
        for p in ${lib.concatStringsSep " " (lib.attrValues packages)}; do
          [ -e "$p/home/root/$file" ] && echo "~/$file: placed by the Vellum package $(basename "$p" | cut -d- -f2-) and by the configuration" >&2
        done
        clash=1
      fi
    done < "$otherFilesPath"
    if [ -n "$clash" ]; then
      echo "Install each only once: from remarkable.vellum.packages, or from the rest of the configuration (remarkable.xovi.extensions...)" >&2
      exit 1
    fi
  '';

  # Their systemd units, by name: the file in each package
  units = lib.concatMapAttrs (name: p: lib.genAttrs p.passthru.vellum.units
    (unit: "${p}/share/renix/vellum/units/${unit}")) packages;

  # name and store path of each package, one per line, to compare switches
  manifest = lib.concatStrings (lib.mapAttrsToList (name: p: "${name} ${p}\n") packages);
  state = "$HOME/.local/state/renix/vellum";
in
{
  options.remarkable.vellum.packages = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    example = [ "rm-shot" "ghostbuster" ];
    description = ''
      Vellum packages (and subpackages) to install, by name. What reNix
      provides itself (xovi, AppLoad, qt-resource-rebuilder) is configured
      in remarkable.xovi instead.
    '';
  };

  config = {
    assertions =
      lib.concatMap (name: map (dep: {
        assertion = config.remarkable.packages ? ${renixProvides.${dep}.package};
        message = "remarkable.vellum.packages: ${name} needs ${dep}, which reNix provides: set ${renixProvides.${dep}.enable}";
      }) (lib.filter (n: renixProvides ? ${n}) (depNames name))) selected
      ++ lib.concatMap (name: map (other: {
        assertion = !(packages ? ${other});
        message = "remarkable.vellum.packages: ${name} can't be installed with ${other}";
      }) (conflictsOf name)) selected;

    # The packages whose files reNix changes from Vellum's (vellum/fixes.nix),
    # or builds from its own recipes (vellum/recipes)
    warnings = map (name: let v = packages.${name}.passthru.vellum; in
        if (v.recipe or "") == "reNix"
        then "remarkable.vellum.packages: ${name} is built from reNix's own recipe (vellum/recipes/${name}), not Vellum's, because ${v.fix}. Report problems with it to reNix"
        else "remarkable.vellum.packages: reNix changes ${name} from Vellum's package, because ${v.fix}. Report problems with it to reNix")
      (lib.filter (name: (packages.${name}.passthru.vellum.fix or null) != null) selected);

    home.file = lib.mkIf (cfg.packages != [ ]) ({
      "." = { source = tree; recursive = true; };
    } // lib.mapAttrs' (unit: source: lib.nameValuePair ".local/share/renix/boot-units/${unit}" { inherit source; }) units);

    # Warnings: the OS outside a package's range, a boot unit missing from
    # the root filesystem (after an OS update, or a new package's)
    home.activation.renixVellumChecks = lib.mkIf (cfg.packages != [ ]) (lib.hm.dag.entryAfter [ "renixVellumAfter" ] ''
      renixOs=$( (grep 'RELEASE_VERSION=' /usr/share/remarkable/update.conf 2>/dev/null \
        || grep 'IMG_VERSION=' /etc/os-release 2>/dev/null) | head -n 1 | sed 's/.*=//;s/"//g' || true)
      # renixVersionLe A B: A <= B
      renixVersionLe() { [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -n 1)" = "$1" ]; }
      renixOsIn() { # op version
        case "$1" in
          ">=") renixVersionLe "$2" "$renixOs" ;;
          ">") renixVersionLe "$2" "$renixOs" && [ "$2" != "$renixOs" ] ;;
          "<=") renixVersionLe "$renixOs" "$2" ;;
          "<") renixVersionLe "$renixOs" "$2" && [ "$renixOs" != "$2" ] ;;
          "=") [ "$renixOs" = "$2" ] || case "$renixOs" in "$2".*) true ;; *) false ;; esac ;;
          *) true ;;
        esac
      }
      if [ -n "$renixOs" ]; then
        ${lib.concatMapStrings (name: lib.concatMapStrings (r: ''
          renixOsIn ${lib.escapeShellArg r.op} ${lib.escapeShellArg r.version} \
            || warnEcho ${lib.escapeShellArg "Vellum: ${name} is for remarkable-os${r.op}${r.version}, and this is"} "$renixOs: it may not work"
        '') (osRangeOf name)) selected}
      fi
      ${lib.concatMapStrings (unit: ''
        renixUnit=${units.${unit}}
        renixUnitOk=1
        cmp -s "$renixUnit" /etc/systemd/system/${unit} || renixUnitOk=
        for target in $(sed -n 's/^WantedBy=//p' "$renixUnit"); do
          [ -L "/etc/systemd/system/$target.wants/${unit}" ] || renixUnitOk=
        done
        [ -n "$renixUnitOk" ] || warnEcho "Vellum: the boot unit ${unit} is missing or out of date (after an OS update?): re-run reNix's installer"
      '') (lib.attrNames units)}
    '');

    # Hooks run as Vellum runs them, also once every package is removed; old
    # paths stay in the store as long as the previous generation does
    home.activation.renixVellumBefore = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
      renixVellumHook() { # path hook
        if [ -x "$1/share/renix/vellum/hooks/$2" ]; then
          noteEcho "Vellum: $2 for $(basename "$1")"
          # With the tablet's tools first, as Vellum runs them (mount,
          # systemctl...): activation's PATH has only its own
          run env VELLUM_PURGE=0 PATH="/usr/sbin:/usr/bin:/sbin:/bin:$PATH" "$1/share/renix/vellum/hooks/$2" || warnEcho "Vellum: $2 failed for $1"
        fi
      }
      # The path a package had at the last switch, if any (empty otherwise:
      # activation runs with errexit and pipefail, so no failing grep, and
      # its PATH has no awk)
      renixVellumOld() {
        if [ -f "${state}" ]; then
          while read -r n p; do if [ "$n" = "$1" ]; then echo "$p"; fi; done < "${state}"
        fi
      }
      while read -r name path; do
        [ -n "$name" ] || continue
        old=$(renixVellumOld "$name")
        if [ -z "$old" ]; then renixVellumHook "$path" preinstall
        elif [ "$old" != "$path" ]; then renixVellumHook "$path" preupgrade
        fi
      done <<'MANIFEST'
${manifest}MANIFEST
      if [ -f "${state}" ]; then
        while read -r name path; do
          grep -q "^$name " <<'MANIFEST' || renixVellumHook "$path" predeinstall
${manifest}MANIFEST
        done < "${state}"
      fi
    '';

    home.activation.renixVellumAfter = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      while read -r name path; do
        [ -n "$name" ] || continue
        while read -r dir; do run mkdir -p "$HOME/$dir"; done < "$path/share/renix/vellum/dirs"
        old=$(renixVellumOld "$name")
        if [ -z "$old" ]; then renixVellumHook "$path" postinstall
        elif [ "$old" != "$path" ]; then renixVellumHook "$path" postupgrade
        fi
        # As Vellum's hooks do, its running units restart on new files
        if [ "$old" != "$path" ]; then
          for unit in "$path"/share/renix/vellum/units/*; do
            [ -e "$unit" ] || continue
            case "$(basename "$unit")" in *@.*) continue ;; esac
            # The tablet's systemctl: activation's PATH has only its own tools
            run /usr/bin/systemctl try-reload-or-restart "$(basename "$unit")" || warnEcho "Vellum: couldn't restart $(basename "$unit")"
          done
        fi
        if [ "$old" != "$path" ] && [ -d "$path/home/root/xovi" ]; then
          noteEcho "Vellum: $name changed xovi's files: run ~/xovi/start to load them (restarts xochitl)"
        fi
      done <<'MANIFEST'
${manifest}MANIFEST
      if [ -f "${state}" ]; then
        while read -r name path; do
          if ! grep -q "^$name " <<'MANIFEST'; then
${manifest}MANIFEST
            renixVellumHook "$path" postdeinstall
            for unit in "$path"/share/renix/vellum/units/*; do
              [ -e "$unit" ] || continue
              unit=$(basename "$unit")
              if [ -e "/etc/systemd/system/$unit" ]; then
                warnEcho "Vellum: $name's boot unit $unit is still on the root filesystem: remove it with: systemctl disable --now $unit; mount -o remount,rw /; rm /etc/systemd/system/$unit; mount -o remount,ro /"
              fi
            done
            if [ -d "$path/home/root/xovi" ]; then
              noteEcho "Vellum: $name removed from xovi's files: run ~/xovi/start to unload it (restarts xochitl)"
            fi
          fi
        done < "${state}"
      fi
      run mkdir -p "$(dirname "${state}")"
      if [ -z "''${DRY_RUN:-}" ]; then
        printf '%s' ${lib.escapeShellArg manifest} > "${state}"
      fi
    '';
  };
}
