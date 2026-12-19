#!/bin/sh
# Deletes reChords' CA output and its realisations, then builds the native
# derivation with the laptop's cache as a substituter
. ~/.nix-profile/etc/profile.d/nix.sh
export NIX_CONFIG="extra-experimental-features = ca-derivations"
cd /home/root/ca-exp
CACHE=${1:-cache2}
SQ=$(ls -d /nix/store/*-sqlite-*-bin | head -n 1)/bin/sqlite3
DB=/nix/var/nix/db/db.sqlite
P=/nix/store/4rvfq9q8lwqrwrgcxz3qqib6ilny2n9c-rechords-unstable-20261219120903
nix store delete $P 2>&1 | tail -n 1
$SQ $DB "delete from BuildTraceV3 where outputPath = '$P';"
echo "local realisations left: $($SQ $DB "select count(*) from BuildTraceV3 where outputPath = '$P';")"
echo "=== build"
time nix build -vvvv --impure --no-link --print-out-paths .#native-ca \
  --option extra-substituters "file:///home/root/ca-exp/$CACHE" \
  --option extra-trusted-public-keys "$(cat /home/root/ca-exp/test-key.pub)" 2>&1 \
  | grep -iE "doi|realisation|signature|will be built|^building '|^copying path|^/nix/store" | grep -v "^evaluating\|cache hit\|cache entry\|Fix-signatures\|getenv-signature" | head -n 20
echo "=== realisations now"
$SQ $DB "select drvPath, signatures from BuildTraceV3 where outputPath = '$P';"
