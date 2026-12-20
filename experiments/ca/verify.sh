#!/usr/bin/env bash
# Has Nix itself check a cache made by publish.sh, as a tablet would use it:
# a fresh store that may not build anything and requires signatures gets
# INSTALLABLE from the cache. A wrong path, key or signature fails here.
#
#   verify.sh CACHE PUBLIC_KEY_FILE INSTALLABLE...
#
# INSTALLABLE... as publish.sh takes it.
#
# The derivation's build inputs are downloaded too (from cache.nixos.org):
# Nix fetches them before it looks for a CA derivation's output.
set -euo pipefail

NIX_REF="github:NixOS/nix/$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["version"])' "$(dirname "$0")/../../nix.json")#nix^out"
CACHE=$(realpath "$1") PUB=$(cat "$2")
shift 2
DIR=$(mktemp -d "${TMPDIR:-/tmp}/renix-verify.XXXXXX")
trap 'chmod -R u+w "$DIR"; rm -rf "$DIR"' EXIT

mkdir -p "$DIR/etc" "$DIR/root" "$DIR/cache"
cat > "$DIR/etc/nix.conf" <<EOF
experimental-features = nix-command flakes ca-derivations
store = local?root=$DIR/root
substituters = file://$CACHE https://cache.nixos.org
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= $PUB
require-sigs = true
max-jobs = 0
EOF
NIX=$(nix build --no-link --print-out-paths "$NIX_REF")/bin/nix
nix() { NIX_CONF_DIR=$DIR/etc NIX_USER_CONF_FILES=$DIR/etc/nix.conf XDG_CACHE_HOME=$DIR/cache "$NIX" "$@"; }

nix build --impure --no-link --print-out-paths "$@"
nix store build-trace info --impure --json "$@"
