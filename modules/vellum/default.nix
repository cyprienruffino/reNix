# Vellum's packages, built from their own recipes (lib/vellum):
#
#   remarkable.vellum.packages = [ "appload" "qt-resource-rebuilder" ];
#
# Their dependencies that are Vellum packages too come along, except what
# reNix itself provides (its catalogue: xovi, qt-resource-rebuilder...),
# which must be enabled where it's configured (remarkable.xovi.extensions...).
# Their files are linked into /home/root, and their hooks run as Vellum would run them:
# pre/postinstall for new packages, pre/postupgrade for changed ones, and
# pre/postdeinstall (from the previous generation) for removed ones.
#
# Not supported yet: packages that compile (build()), and packages with
# files outside /home/root (systemd units...), which are refused.
{ config, lib, pkgs, renix, ... }:

let
  cfg = config.remarkable.vellum;
  available = renix.lib.vellumPackagesFor pkgs;

  # "xovi>=0.3.2-r1" -> "xovi"; conflicts ("!...") and virtuals are skipped
  depName = dep: lib.head (builtins.match "([^<>=~]+).*" dep);
  depNames = name: map depName (lib.filter (d: !lib.hasPrefix "!" d) available.${name}.passthru.vellum.depends);
  # What reNix provides comes from its own builds, not Vellum's
  provided = renix.renixPackages;
  depsOf = name: lib.filter (n: available ? ${n} && !(provided ? ${n})) (depNames name);

  get = name: available.${name} or (throw "reNix: no Vellum package named ${name} (or it isn't supported yet)");
  selected = map (e: e.key) (builtins.genericClosure {
    startSet = map (name: { key = name; }) cfg.packages;
    operator = e: map (name: { key = name; }) (depsOf (get e.key).pname);
  });
  packages = lib.genAttrs selected get;

  # Their files, merged into one tree mirroring /home/root
  tree = pkgs.runCommand "renix-vellum-tree" { } ''
    mkdir -p $out
    ${lib.concatMapStrings (p: ''
      if [ -s ${p}/share/renix/vellum/outside ]; then
        echo "Vellum package ${p.pname} installs outside /home/root, which reNix doesn't support yet:" >&2
        cat ${p}/share/renix/vellum/outside >&2
        exit 1
      fi
      if [ -d ${p}/home/root ]; then
        cp -rs --no-preserve=mode ${p}/home/root/. $out/
      fi
    '') (lib.attrValues packages)}
  '';

  # name and store path of each package, one per line, to compare switches
  manifest = lib.concatStrings (lib.mapAttrsToList (name: p: "${name} ${p}\n") packages);
  state = "$HOME/.local/state/renix/vellum";
in
{
  options.remarkable.vellum.packages = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    example = [ "appload" "qt-resource-rebuilder" ];
    description = "Vellum packages (and subpackages) to install, by name";
  };

  config = {
    assertions = lib.concatMap (name: map (dep: {
      assertion = config.remarkable.packages ? ${dep};
      message = "remarkable.vellum.packages: ${name} needs ${dep}, which reNix provides: enable it (remarkable.xovi.extensions.${dep}, or remarkable.xovi.enable for xovi)";
    }) (lib.filter (n: provided ? ${n}) (depNames name))) selected;

    home.file."." = lib.mkIf (cfg.packages != [ ]) { source = tree; recursive = true; };

    # Hooks run as Vellum runs them, also once every package is removed; old
    # paths stay in the store as long as the previous generation does
    home.activation.renixVellumBefore = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
      renixVellumHook() { # path hook
        if [ -x "$1/share/renix/vellum/hooks/$2" ]; then
          noteEcho "Vellum: $2 for $(basename "$1")"
          run env VELLUM_PURGE=0 "$1/share/renix/vellum/hooks/$2" || warnEcho "Vellum: $2 failed for $1"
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
