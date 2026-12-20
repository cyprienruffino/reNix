#!/usr/bin/env bash
# Publishes a cross build as the output of a native content-addressed
# derivation, into a file binary cache a tablet substitutes from.
#
#   publish.sh CACHE SECRET_KEY_FILE INSTALLABLE CROSS_OUTPUT
#
# INSTALLABLE is the native derivation, content-addressed, as a flake output
# (e.g. .#rechords-native-ca); CROSS_OUTPUT the PC's cross build of it.
#
# Everything runs on the tablets' Nix version (pinned below) against a store
# of its own, in $RENIX_PUBLISH_DIR: content-addressed derivations are
# enabled there only, never on the PC's own Nix. Nix computes the CA path,
# the resolved derivation and the cache's contents; sign-trace.py adds the
# one entry Nix has no command for, and verify.sh has Nix check it.
set -euo pipefail

NIX_REF="github:NixOS/nix/2.36.1#nix^out"
HERE=$(cd "$(dirname "$0")" && pwd)
CACHE=$(realpath -m "$1") KEY=$(realpath "$2") INSTALLABLE=$3 CROSS=$4
DIR=${RENIX_PUBLISH_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/renix/publish}

mkdir -p "$DIR/etc" "$DIR/root" "$DIR/cache"
cat > "$DIR/etc/nix.conf" <<EOF
experimental-features = nix-command flakes ca-derivations
store = local?root=$DIR/root
substituters = https://cache.nixos.org
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=
EOF
NIX=$(nix build --no-link --print-out-paths "$NIX_REF")/bin/nix
nix() { NIX_CONF_DIR=$DIR/etc NIX_USER_CONF_FILES=$DIR/etc/nix.conf XDG_CACHE_HOME=$DIR/cache "$NIX" "$@"; }

# The cross build, from the PC's store (its references are native paths)
nix copy --from daemon --no-check-sigs "$CROSS"

# The native derivation and the key of its build trace: the derivation
# resolved, inputs replaced by their outputs
drv=$(nix eval --raw "$INSTALLABLE.drvPath")
name=$(nix eval --raw "$INSTALLABLE.name")
nix derivation show -r "$drv" > "$DIR/show.json"
resolved=$(python3 -I "$HERE/resolve.py" "$DIR/show.json" "$(basename "$drv")" \
  | nix derivation add --dry-run)

# The CA path: a content-addressed copy of the cross build, which Nix hashes
# as it would the native build's output
flake=${INSTALLABLE%%#*}
nixpkgs=$(nix eval --raw --impure --expr "let f = builtins.getFlake (toString $(realpath "$flake")); in
  (f.inputs.nixpkgs or f.inputs.reNix.inputs.nixpkgs).outPath")
out=$(nix build --impure --no-link --print-out-paths --file "$HERE/copy.nix" \
  --argstr path "$CROSS" --argstr name "$name" --arg nixpkgs "$nixpkgs")

# The cache: NARs and narinfos from Nix (a binary cache holds whole
# closures, so the native references come along), then the signed build
# trace entry
nix copy --to "file://$CACHE" "$out"
# (Python runs from the PC's own store: the private one's paths can't run)
python=$(command nix build --no-link --print-out-paths --impure --expr "
  let f = builtins.getFlake (toString $(realpath "$flake")); in
  (import (f.inputs.nixpkgs or f.inputs.reNix.inputs.nixpkgs) { }).python3.withPackages (p: [ p.pynacl ])")
"$python/bin/python3" -I "$HERE/sign-trace.py" "$CACHE" "$KEY" "$resolved" "$out"

echo "$resolved^out -> $out"
