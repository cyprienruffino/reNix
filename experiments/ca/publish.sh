#!/usr/bin/env bash
# Publishes a cross build as the output of a native content-addressed
# derivation, into a file binary cache a tablet substitutes from.
#
#   publish.sh CACHE SECRET_KEY_FILE FILE CROSS_ATTR NATIVE_ATTR
#
# FILE's NATIVE_ATTR is the native derivation, content-addressed, and its
# CROSS_ATTR the cross build of it. FILE is called with
# { published = CACHE/renix-published.json; }.
#
# Everything runs on the tablets' Nix version (pinned below) against a store
# of its own, in $RENIX_PUBLISH_DIR: content-addressed derivations are
# enabled there only, never on the PC's own Nix. Nix computes the CA path,
# the resolved derivation and the cache's contents; sign-trace.py adds the
# one entry Nix has no command for, and verify.sh has Nix check it.
#
# Packages with content-addressed inputs are published after those inputs:
# CACHE/renix-published.json records each one's CA path, which resolving its
# dependents needs, and their cross builds link against. Those are built in
# the private store too, where the CA paths are (the PC's Nix, if older,
# may not even accept them: 2.34 hashes self-references differently).
set -euo pipefail

NIX_REF="github:NixOS/nix/$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["version"])' "$(dirname "$0")/../../nix.json")#nix^out"
HERE=$(cd "$(dirname "$0")" && pwd)
RENIX=git+file://$(cd "$HERE/../.." && pwd)
CACHE=$(realpath -m "$1") KEY=$(realpath "$2") FILE=$(realpath "$3") CROSS_ATTR=$4 NATIVE_ATTR=$5
DIR=${RENIX_PUBLISH_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/renix/publish}
PUBLISHED=$CACHE/renix-published.json

mkdir -p "$DIR/etc" "$DIR/root" "$DIR/cache" "$CACHE"
cat > "$DIR/etc/nix.conf" <<EOF
experimental-features = nix-command flakes ca-derivations dynamic-derivations
store = local?root=$DIR/root
substituters = https://cache.nixos.org
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=
EOF
NIX=$(nix build --no-link --print-out-paths "$NIX_REF")/bin/nix
nix() { NIX_CONF_DIR=$DIR/etc NIX_USER_CONF_FILES=$DIR/etc/nix.conf XDG_CACHE_HOME=$DIR/cache "$NIX" "$@"; }
[ -f "$PUBLISHED" ] || echo '{}' > "$PUBLISHED"
# copy.nix's tools come from reNix's nixpkgs
nixpkgs=$(nix eval --raw --impure --expr "(builtins.getFlake \"$RENIX\").inputs.nixpkgs.outPath")

args=(--impure --file "$FILE" --argstr published "$PUBLISHED")

# The cross build (its references are native paths, or CA paths published
# before it)
CROSS=$(nix build --no-link --print-out-paths "${args[@]}" "$CROSS_ATTR")

# The native derivation
drv=$(nix eval --raw "${args[@]}" "$NATIVE_ATTR.drvPath")
name=$(nix eval --raw "${args[@]}" "$NATIVE_ATTR.name")
nix derivation show -r "$drv" > "$DIR/show.json"

# Its content-addressed inputs: for each, the placeholder its derivation
# refers to it by, from Nix, and its published path
python3 -I "$HERE/../../deploy/resolve.py" --ca-inputs "$DIR/show.json" "$(basename "$drv")" > "$DIR/ca-inputs.txt"
: > "$DIR/ca-inputs-full.txt"
while read -r dep output; do
  placeholder=$(nix eval --raw --impure --expr \
    "builtins.unsafeDiscardStringContext (builtins.outputOf (builtins.storePath \"/nix/store/$dep\") \"$output\")")
  path=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))[sys.argv[2]][sys.argv[3]])' \
    "$PUBLISHED" "$dep" "$output") || { echo "$dep^$output isn't published yet" >&2; exit 1; }
  echo "$dep $output $placeholder $path" >> "$DIR/ca-inputs-full.txt"
done < "$DIR/ca-inputs.txt"
python3 -I -c '
import json, sys
ca = {}
for line in open(sys.argv[1]):
    dep, output, placeholder, path = line.split()
    ca.setdefault(dep, {})[output] = {"placeholder": placeholder, "path": path}
json.dump(ca, open(sys.argv[2], "w"))' "$DIR/ca-inputs-full.txt" "$DIR/ca-inputs.json"

# The key of its build trace: the derivation resolved
resolved=$(python3 -I "$HERE/../../deploy/resolve.py" "$DIR/show.json" "$(basename "$drv")" "$DIR/ca-inputs.json" \
  | nix derivation add --dry-run)

# The CA path: a content-addressed copy of the cross build, which Nix hashes
# as it would the native build's output
out=$(nix build --impure --no-link --print-out-paths --file "$HERE/../../deploy/copy.nix" \
  --argstr path "$CROSS" --argstr name "$name" --arg nixpkgs "$nixpkgs")

# The cache: NARs and narinfos from Nix (a binary cache holds whole
# closures, so the native references come along), then the signed build
# trace entry
nix copy --to "file://$CACHE" "$out"
# (Python runs from the PC's own store: the private one's paths can't run)
python=$(command nix build --no-link --print-out-paths --impure --expr \
  "(import (builtins.getFlake \"$RENIX\").inputs.nixpkgs { }).python3.withPackages (p: [ p.pynacl ])")
"$python/bin/python3" -I "$HERE/../../deploy/sign-trace.py" "$CACHE" "$KEY" "$resolved" "$out"

# For its dependents
python3 -I -c '
import json, sys
p = json.load(open(sys.argv[1]))
p[sys.argv[2]] = {"out": sys.argv[3]}
json.dump(p, open(sys.argv[1], "w"), indent=1, sort_keys=True)' "$PUBLISHED" "$(basename "$drv")" "$out"

echo "$resolved^out -> $out"
