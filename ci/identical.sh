#!/usr/bin/env bash
# Builds one side of ci/identical.nix and prints its paths, by package:
#   ci/identical.sh native|cross > SIDE.json
# with Nix at nix.json's version, content-addressed derivations enabled
set -euo pipefail
nix build --no-link --impure --json --file "$(dirname "$0")/identical.nix" "$1" |
    python3 -I -c '
import json, sys
paths = sorted(d["outputs"]["out"] for d in json.load(sys.stdin))
json.dump({p[44:]: p for p in paths}, sys.stdout, indent=1)'
