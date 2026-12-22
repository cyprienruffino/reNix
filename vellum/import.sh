#!/usr/bin/env bash
# Generates vellum/index.json from a checkout of Vellum's packages
# (github.com/vellum-dev/vellum), so that Nix never has to parse a VELBUILD:
# for each package and subpackage, its version, description, dependencies,
# hooks, systemd units, and every source with its SHA-512. reNix's derivations then run
# the VELBUILDs themselves (lib/vellum).
#
#   vellum/import.sh VELLUM_CHECKOUT > vellum/index.json
#
# Run it after bumping the vellum input, from the same commit (the index
# records it, and lib/vellum checks they match).
set -euo pipefail

repo=${1:?usage: import.sh VELLUM_CHECKOUT}
rev=$(git -C "$repo" rev-parse HEAD)
hooks="preinstall postinstall preupgrade postupgrade predeinstall postdeinstall postosupgrade"

# Prints one package's (or subpackage's) JSON. Runs in a subshell, with the
# VELBUILD already sourced; $1 is the subpackage function, if any.
describe() {
    local fn=${1:-}
    local name=$pkgname
    if [ -n "$fn" ]; then
        # A subpackage's systemd units are its own, as vbuild reads them
        unset -f package $hooks
        unset systemdunits
        name=$subname
        "$fn" >/dev/null 2>&1 || true
    fi
    local defined=()
    for h in $hooks; do
        declare -F "$h" >/dev/null && defined+=("$h")
    done
    jq -n --arg name "$name" --arg fn "$fn" --arg desc "${pkgdesc:-}" \
        --arg depends "${depends:-}" --arg category "${category:-}" \
        --arg hooks "${defined[*]}" --arg units "${systemdunits:-}" \
        '{ name: $name, function: $fn, description: $desc, category: $category,
           depends: ($depends | split("\\s+"; null) | map(select(. != ""))),
           hooks: ($hooks | split(" ") | map(select(. != ""))),
           units: ($units | split("\\s+"; null) | map(select(. != ""))) }'
}

for dir in "$repo"/packages/*/; do
    pkg=$(basename "$dir")
    [ -f "$dir/VELBUILD" ] || continue
    (
        CARCH=aarch64
        srcdir=/nonexistent pkgdir=/nonexistent subpkgdir=/nonexistent
        # shellcheck disable=SC1091
        . "$dir/VELBUILD" >/dev/null 2>&1 || { echo "skipping $pkg: VELBUILD failed" >&2; exit 0; }

        # Sources: "name::url", a URL, or a file next to the VELBUILD
        sources=$(for entry in ${source:-}; do
            case "$entry" in
                *::*) jq -n --arg n "${entry%%::*}" --arg u "${entry#*::}" '{name: $n, url: $u}' ;;
                *://*) jq -n --arg n "${entry##*/}" --arg u "$entry" '{name: $n, url: $u}' ;;
                *) jq -n --arg n "$entry" '{name: $n, local: true}' ;;
            esac
        done | jq -s .)
        # sha512sums: hash and name, alternating, whatever the layout
        sums=$(read -r -d '' -a words <<< "${sha512sums:-}" || true
            for ((i = 0; i + 1 < ${#words[@]}; i += 2)); do
                jq -n --arg n "${words[i+1]}" --arg h "${words[i]}" '{($n): $h}'
            done | jq -s 'add // {}')

        main=$(describe)
        subs=$(for entry in ${subpackages:-}; do
            subname=${entry%%:*}
            # abuild's: name:function, or the name's last part (foo-doc: doc)
            case "$entry" in
                *:*) fn=${entry#*:} ;;
                *) fn=${subname##*-} ;;
            esac
            ( describe "$fn" )
        done | jq -s .)

        # The container image build() runs in, for aarch64
        img=$(if declare -F image >/dev/null; then image 2>/dev/null; else echo "${image:-}"; fi)

        jq -n --arg pkg "$pkg" --arg ver "$pkgver" --arg rel "${pkgrel:-0}" \
            --arg image "$img" --arg options "${options:-}" \
            --arg arch "${arch:-}" --arg license "${license:-}" --arg url "${url:-}" \
            --argjson build "$(declare -F build >/dev/null && echo true || echo false)" \
            --argjson sources "$sources" --argjson sums "$sums" \
            --argjson main "$main" --argjson subs "$subs" \
            '{ ($pkg): { version: $ver, release: $rel, url: $url, license: $license,
               arch: ($arch | split(" ")), build: $build, image: $image,
               options: ($options | split("\\s+"; null) | map(select(. != ""))),
               sources: ($sources | map(. + (if .local then {} else { sha512: $sums[.name] } end))),
               main: $main, subpackages: $subs } }'
    ) || echo "skipping $pkg" >&2
done | jq -s --arg rev "$rev" '{ rev: $rev, packages: add }'
