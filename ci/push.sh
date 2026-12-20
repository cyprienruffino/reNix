#!/usr/bin/env bash
# Pushes store paths and what they need to reNix's binary cache, except what
# cache.nixos.org has already: the cache only holds reNix's own builds.
#   ci/push.sh PATH...    (with CACHIX_AUTH_TOKEN set)
set -euo pipefail
nix path-info -r "$@" | while read -r path; do
    nix path-info --store https://cache.nixos.org "$path" >/dev/null 2>&1 || echo "$path"
done | tee /dev/stderr | cachix push renix
