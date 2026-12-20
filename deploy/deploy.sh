# renix-deploy: deploys a tablet's home-manager configuration from a PC.
# The PC cross-compiles reNix's packages the config uses (lib/cross.nix) and
# publishes each as the output of the tablet's native, content-addressed,
# derivation: its store path, pushed to the tablet, and a build trace entry
# signed by the PC's key. The tablet then switches to the config itself,
# getting those packages through the entries instead of compiling them.
#
#   renix-deploy --host root@TABLET [--config DIR] [--name NAME]
#
#   --host HOST    the tablet, over SSH (root@10.11.99.1 over USB)
#   --config DIR   the config flake (default: the current directory)
#   --name NAME    its homeConfigurations entry (default: root@<its hostname>)
#
# Everything runs on the tablets' Nix version, pinned below, against a store
# of its own in ~/.cache/renix/deploy, with content-addressed derivations
# enabled there only: the PC's own Nix only fetches that version. The PC's
# key is in ~/.config/renix (made on first use).
#
# Set by the package: RENIX_DEPLOY_LIB (this folder: copy.nix, resolve.py,
# sign-trace.py, packages.nix).

usage() {
    cat <<'USAGE'
Deploys a tablet's home-manager configuration from a PC: cross-compiles
reNix's packages it uses, pushes them, and has the tablet switch to it.

  renix-deploy --host root@TABLET [--config DIR] [--name NAME]

  --host HOST    the tablet, over SSH (root@10.11.99.1 over USB)
  --config DIR   the config flake (default: the current directory)
  --name NAME    its homeConfigurations entry (default: root@<its hostname>)
USAGE
}

host=
config=.
name=

while [ $# -gt 0 ]; do
    case "$1" in
        --host) host=$2; shift 2 ;;
        --config) config=$2; shift 2 ;;
        --name) name=$2; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "unknown option: $1 (see --help)" >&2; exit 1 ;;
    esac
done
[ -n "$host" ] || { echo "--host is required (see --help)" >&2; exit 1; }
config=$(realpath "$config")
[ -n "$name" ] || name=root@$(ssh "$host" uname -n)

NIX_REF="github:NixOS/nix/2.36.1#nix^out"
LIB=$RENIX_DEPLOY_LIB
DIR=${XDG_CACHE_HOME:-$HOME/.cache}/renix/deploy
KEYS=${XDG_CONFIG_HOME:-$HOME/.config}/renix
TABLET_NIX=/home/root/.nix-profile/bin
TRACES=/home/root/.local/state/renix/build-trace # on the tablet
# A non-interactive SSH shell on the tablet has no Nix on its PATH
tablet="ssh-ng://$host?remote-program=$TABLET_NIX/nix-daemon"

step() { printf '\033[1m==> %s\033[0m\n' "$*"; }

mkdir -p "$DIR/etc" "$DIR/root" "$DIR/cache" "$DIR/build-trace" "$KEYS"
cat > "$DIR/etc/nix.conf" <<EOF
experimental-features = nix-command flakes ca-derivations dynamic-derivations
store = local?root=$DIR/root
# What the PC's own store has (sources, cross builds, toolchains) too
substituters = daemon?trusted=true&priority=10 https://cache.nixos.org
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=
EOF
pnix=$(command nix build --no-link --print-out-paths "$NIX_REF")/bin/nix
pnixenv() { NIX_CONF_DIR=$DIR/etc NIX_USER_CONF_FILES=$DIR/etc/nix.conf XDG_CACHE_HOME=$DIR/cache "$@"; }
nix() { pnixenv "$pnix" "$@"; }
nix-store() { pnixenv "${pnix%/nix}/nix-store" "$@"; }

if [ ! -f "$KEYS/signing-key" ]; then
    step "Making this PC's signing key, in $KEYS"
    (umask 077; nix key generate-secret --key-name "renix-$(uname -n)-1" > "$KEYS/signing-key")
    nix key convert-secret-to-public < "$KEYS/signing-key" > "$KEYS/signing-key.pub"
fi
pub=$(cat "$KEYS/signing-key.pub")
traces=$DIR/build-trace
[ -f "$traces/nix-cache-info" ] || printf 'StoreDir: /nix/store\n' > "$traces/nix-cache-info"

step "Evaluating $config#homeConfigurations.$name"
nix eval --impure --json --expr \
    "(import $LIB/packages.nix { config = \"$config\"; name = \"$name\"; }).plan" > "$DIR/plan.json"
plan() { python3 -I -c 'import json, sys; v = json.load(open(sys.argv[1]))
for k in sys.argv[2:]: v = v[k]
print("\n".join(v) if isinstance(v, dict) else v)' "$DIR/plan.json" "$@"; }
generation=$(plan generation)
nixpkgs=$(plan nixpkgs)
nix derivation show -r "$generation" > "$DIR/show.json"

# The packages to publish: those of the generation's closure
published=()
for pkg in $(plan packages); do
    drv=$(plan packages "$pkg" drvPath)
    python3 -I -c 'import json, os, sys; sys.exit(os.path.basename(sys.argv[2]) not in json.load(open(sys.argv[1]))["derivations"])' \
        "$DIR/show.json" "$drv" || continue

    step "Cross-compiling $pkg"
    cross=$(nix build --no-link --print-out-paths "$(plan packages "$pkg" cross)^out")

    # The key of its build trace: the native derivation, resolved, with its
    # downloads' paths (reNix's packages have no other content-addressed
    # inputs)
    python3 -I "$LIB/resolve.py" --fixed-inputs "$DIR/show.json" "$(basename "$drv")" \
        | while read -r dep output; do
            echo "$dep $output $(nix-store -q --outputs "/nix/store/$dep")"
        done | python3 -I -c '
import json, sys
inputs = {}
for line in sys.stdin:
    dep, output, path = line.split()
    inputs.setdefault(dep, {})[output] = {"path": path}
json.dump(inputs, sys.stdout)' > "$DIR/inputs.json"
    resolved=$(python3 -I "$LIB/resolve.py" "$DIR/show.json" "$(basename "$drv")" "$DIR/inputs.json" \
        | nix derivation add --dry-run)
    # Its CA path: Nix hashes a CA copy of the cross build, as it would the
    # native build's output
    out=$(nix build --impure --no-link --print-out-paths --file "$LIB/copy.nix" \
        --argstr path "$cross" --argstr name "$(plan packages "$pkg" name)" --arg nixpkgs "$nixpkgs")
    python3 -I "$LIB/sign-trace.py" "$traces" "$KEYS/signing-key" "$resolved" "$out"
    published+=("$out")
    echo "    $out"
done

if [ ${#published[@]} -gt 0 ]; then
    step "Copying ${#published[@]} packages to $host"
    # Their references (glibc, Qt...) the tablet gets from cache.nixos.org
    nix copy --substitute-on-destination --to "$tablet" "${published[@]}"
    # shellcheck disable=SC2029 # meant to expand here, on the PC
    tar -C "$traces" -cf - . | ssh "$host" "mkdir -p $TRACES && tar -C $TRACES -xf -"
fi

step "Copying the config to $host"
source=$(nix flake archive --json --to "$tablet" "$config" | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["path"])')

step "Switching $host to it"
# shellcheck disable=SC2029 # meant to expand here, on the PC
ssh "$host" "set -e
  generation=\$($TABLET_NIX/nix build --no-link --print-out-paths \
    --extra-experimental-features ca-derivations \
    --extra-substituters file://$TRACES --extra-trusted-public-keys '$pub' \
    'path:$source#homeConfigurations.\"$name\".activationPackage')
  \$generation/activate"
