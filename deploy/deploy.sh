# renix-deploy: deploys a tablet's home-manager configuration from a PC.
# The PC cross-compiles the packages the config has it build (deploy = true:
# apps of yours that CI doesn't build; lib/cross.nix) and
# publishes each as the output of the tablet's native, content-addressed,
# derivation: its store path, pushed to the tablet, and a build trace entry
# signed by the PC's key. The tablet then switches to the config itself,
# getting those packages through the entries instead of compiling them.
#
#   renix-deploy --host root@TABLET [--config DIR] [--name NAME]
#   renix-deploy --host root@TABLET --gc   (the tablet's in the background)
#
#   --host HOST    the tablet, over SSH (root@10.11.99.1 over USB)
#   --config DIR   the config flake (default: the current directory)
#   --name NAME    its homeConfigurations entry (default: root@<its hostname>)
#
# Publishing runs on the tablets' Nix version (nix.json), against a store
# of its own in ~/.cache/renix/deploy, with content-addressed derivations
# enabled there only: the PC's own Nix only fetches that version. The PC's
# key is in ~/.config/renix (made on first use). Cross-compiling needs an
# x86_64 Linux PC: elsewhere (macOS...), or with nothing for the PC to build,
# it only copies the config, and the tablet builds what it must itself.
#
# Set by the package: RENIX_DEPLOY_LIB (this folder: copy.nix, resolve.py,
# sign-trace.py, packages.nix), and from nix.json RENIX_NIX_VERSION,
# RENIX_CACHE_URL and RENIX_CACHE_KEY.

usage() {
    cat <<'USAGE'
Deploys a tablet's home-manager configuration from a PC: cross-compiles
reNix's packages it uses, pushes them, and has the tablet switch to it.

  renix-deploy --host root@TABLET [--config DIR] [--name NAME]
  renix-deploy --host root@TABLET --gc

  --host HOST    the tablet, over SSH (root@10.11.99.1 over USB)
  --config DIR   the config flake (default: the current directory)
  --name NAME    its homeConfigurations entry (default: root@<its hostname>)
  --gc           instead of deploying, collect garbage: on the tablet (what
                 no kept generation uses; in the background, logged to
                 ~/.local/state/renix/gc.log there) and in this PC's
                 deploy store
USAGE
}

host=
config=.
name=
gc=

while [ $# -gt 0 ]; do
    case "$1" in
        --host) host=$2; shift 2 ;;
        --config) config=$2; shift 2 ;;
        --name) name=$2; shift 2 ;;
        --gc) gc=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "unknown option: $1 (see --help)" >&2; exit 1 ;;
    esac
done
[ -n "$host" ] || { echo "--host is required (see --help)" >&2; exit 1; }
config=$(cd "$config" && pwd -P)
[ -n "$name" ] || [ -n "$gc" ] || name=root@$(ssh "$host" uname -n)

NIX_REF="github:NixOS/nix/$RENIX_NIX_VERSION#nix^out"
LIB=$RENIX_DEPLOY_LIB
DIR=${XDG_CACHE_HOME:-$HOME/.cache}/renix/deploy
KEYS=${XDG_CONFIG_HOME:-$HOME/.config}/renix
TABLET_NIX=/home/root/.nix-profile/bin
TRACES=/home/root/.local/state/renix/build-trace # on the tablet
TRUST=/home/root/.local/state/renix/nix.conf # on the tablet
# A non-interactive SSH shell on the tablet has no Nix on its PATH
tablet="ssh-ng://$host?remote-program=$TABLET_NIX/nix-daemon"

step() { printf '\033[1m==> %s\033[0m\n' "$*"; }

# The tablet suspends whenever nothing holds a wake lock (the kernel's
# autosleep), even while a deploy copies to it or switches it, until a
# packet wakes it: a lock for the whole deploy, released when it ends, or
# after two hours should it never say so
ssh "$host" "echo 'renix-deploy 7200000000000' > /sys/power/wake_lock" 2>/dev/null || true
# shellcheck disable=SC2064 # $host is meant to expand now
trap "ssh '$host' 'echo renix-deploy > /sys/power/wake_unlock' 2>/dev/null || true" EXIT

# The PC's own Nix, for what needs no building
# fetch-closure: a config takes Nix itself by its store path (modules/base)
sysnix() { command nix --extra-experimental-features 'nix-command flakes fetch-closure' "$@"; }
system=$(sysnix eval --raw --impure --expr builtins.currentSystem)

# The tablet switches to the config, from SOURCE (the config, copied to
# it), with the given extra substituters and keys: its nix.conf has them
# only from the generation this switches to, the first time
switch() {
    local source=$1 substituters=$2 keys=$3
    step "Switching $host to it"
    # shellcheck disable=SC2029 # meant to expand here, on the PC
    # The switch's own wake lock (see above): it carries on should the PC
    # stop waiting, and goes with it, or after an hour
    ssh "$host" "set -e
      echo 'renix-switch 3600000000000' > /sys/power/wake_lock 2>/dev/null || true
      trap 'echo renix-switch > /sys/power/wake_unlock 2>/dev/null || true' EXIT
      generation=\$($TABLET_NIX/nix build --no-link --print-out-paths \
        --extra-experimental-features 'ca-derivations fetch-closure' \
        --extra-substituters '$substituters' \
        --extra-trusted-public-keys '$keys' \
        'path:$source#homeConfigurations.\"$name\".activationPackage')
      \$generation/activate"
}

if [ -n "$gc" ]; then
    # The tablet's store: what no generation it kept (modules/base) uses.
    # Deleting many files is slow on its storage (minutes, after a while
    # without): it runs there in the background, logged
    step "Collecting garbage on $host, in the background"
    # shellcheck disable=SC2029 # meant to expand here, on the PC
    ssh "$host" "mkdir -p /home/root/.local/state/renix && nohup sh -c \"echo 'renix-gc 7200000000000' > /sys/power/wake_lock; $TABLET_NIX/nix-store --gc; date; echo renix-gc > /sys/power/wake_unlock\" \
      > /home/root/.local/state/renix/gc.log 2>&1 < /dev/null &"
    echo "    its result will be in ~/.local/state/renix/gc.log on $host"
    [ -d "$DIR/root" ] || exit 0
fi

if [ -z "$gc" ]; then
    # The packages the config has the PC build (deploy = true)
    step "Evaluating $config#homeConfigurations.$name"
    # shellcheck disable=SC2016 # Nix's interpolation, not the shell's
    deployed=$(sysnix eval --json "$config#homeConfigurations.\"$name\".config.remarkable.packages" \
        --apply 'ps: builtins.filter (n: ps.${n}.deploy or false) (builtins.attrNames ps)' \
        | python3 -I -c 'import json, sys; print(" ".join(json.load(sys.stdin)))')
    if [ -z "$deployed" ] || [ "$system" != x86_64-linux ]; then
        if [ -n "$deployed" ]; then
            echo "    The PC builds packages for the tablet only on x86_64 Linux: $host"
            echo "    builds these itself, if it uses them (slowly): $deployed"
        fi
        step "Copying the config to $host"
        source=$(sysnix flake archive --json --to "$tablet" "$config" | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["path"])')
        switch "$source" "$RENIX_CACHE_URL" "$RENIX_CACHE_KEY"
        exit 0
    fi
fi

mkdir -p "$DIR/etc" "$DIR/root" "$DIR/cache" "$DIR/build-trace" "$KEYS"
cat > "$DIR/etc/nix.conf" <<EOF
experimental-features = nix-command flakes ca-derivations dynamic-derivations fetch-closure
store = local?root=$DIR/root
# What the PC's own store has (sources, cross builds, toolchains) too, and
# reNix's binary cache (the libraries a deployed package links against)
substituters = daemon?trusted=true&priority=10 https://cache.nixos.org $RENIX_CACHE_URL
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= $RENIX_CACHE_KEY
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

if [ -n "$gc" ]; then
    # This PC's: nothing in it is a root (builds are --no-link), and all of
    # it can be rebuilt or fetched again. What it published is forgotten
    # with it, so it's published again on the next deploy
    step "Collecting garbage in $DIR"
    nix-store --gc 2>&1 | tail -n 1
    rm -f "$DIR/published.json"
    exit 0
fi
traces=$DIR/build-trace
[ -f "$traces/nix-cache-info" ] || printf 'StoreDir: /nix/store\n' > "$traces/nix-cache-info"

# What this PC published, by native derivation: {drv: {out: path}}. A
# library's dependents link against its published path, so it's published
# first: each round publishes what has its content-addressed inputs
# published, and evaluates the cross builds again with them.
record=$DIR/published.json
[ -f "$record" ] || echo '{}' > "$record"
evaluate() {
    nix eval --impure --json --expr \
        "(import $LIB/packages.nix { config = \"$config\"; name = \"$name\"; published = $record; }).plan" > "$DIR/plan.json"
}
plan() { python3 -I -c 'import json, sys; v = json.load(open(sys.argv[1]))
for k in sys.argv[2:]: v = v[k]
print("\n".join(v) if isinstance(v, dict) else v)' "$DIR/plan.json" "$@"; }
recorded() { python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))[sys.argv[2]][sys.argv[3]])' "$record" "$@" 2>/dev/null; }

evaluate
generation=$(plan generation)
nixpkgs=$(plan nixpkgs)
nix derivation show -r "$generation" > "$DIR/show.json"

# The packages to publish: reNix's of the generation's closure
todo=()
for pkg in $(plan packages); do
    drv=$(plan packages "$pkg" drvPath)
    python3 -I -c 'import json, os, sys; sys.exit(os.path.basename(sys.argv[2]) not in json.load(open(sys.argv[1]))["derivations"])' \
        "$DIR/show.json" "$drv" && todo+=("$pkg")
done

# publish PKG: cross-compiles it and publishes it, if its content-addressed
# inputs are published (else returns 1)
publish() {
    local pkg=$1 drv key out cross resolved
    drv=$(plan packages "$pkg" drvPath)
    key=$(basename "$drv")

    # Its inputs' paths, which its derivation leaves out: downloads', from
    # Nix, and content-addressed inputs' as published, with the placeholders
    # it refers to them by
    : > "$DIR/inputs.txt"
    while read -r dep output; do
        echo "$dep $output $(nix-store -q --outputs "/nix/store/$dep") -" >> "$DIR/inputs.txt"
    done < <(python3 -I "$LIB/resolve.py" --fixed-inputs "$DIR/show.json" "$key")
    while read -r dep output; do
        out=$(recorded "$dep" "$output") || return 1
        echo "$dep $output $out $(nix eval --raw --impure --expr \
            "builtins.unsafeDiscardStringContext (builtins.outputOf (builtins.storePath \"/nix/store/$dep\") \"$output\")")" \
            >> "$DIR/inputs.txt"
    done < <(python3 -I "$LIB/resolve.py" --ca-inputs "$DIR/show.json" "$key")
    python3 -I -c '
import json, sys
inputs = {}
for line in open(sys.argv[1]):
    dep, output, path, placeholder = line.split()
    inputs.setdefault(dep, {})[output] = {"path": path} | ({} if placeholder == "-" else {"placeholder": placeholder})
json.dump(inputs, open(sys.argv[2], "w"))' "$DIR/inputs.txt" "$DIR/inputs.json"

    step "Cross-compiling $pkg"
    cross=$(nix build --no-link --print-out-paths "$(plan packages "$pkg" cross)^out")
    # The key of its build trace: the native derivation, resolved
    resolved=$(python3 -I "$LIB/resolve.py" "$DIR/show.json" "$key" "$DIR/inputs.json" \
        | nix derivation add --dry-run)
    # Its CA path: Nix hashes a CA copy of the cross build, as it would the
    # native build's output
    out=$(nix build --impure --no-link --print-out-paths --file "$LIB/copy.nix" \
        --argstr path "$cross" --argstr name "$(plan packages "$pkg" name)" --arg nixpkgs "$nixpkgs")
    python3 -I "$LIB/sign-trace.py" "$traces" "$KEYS/signing-key" "$resolved" "$out"
    python3 -I -c '
import json, sys
r = json.load(open(sys.argv[1]))
r[sys.argv[2]] = {"out": sys.argv[3]}
json.dump(r, open(sys.argv[1], "w"), indent=1, sort_keys=True)' "$record" "$key" "$out"
    echo "    $out"
}

published=()
while [ ${#todo[@]} -gt 0 ]; do
    left=()
    for pkg in "${todo[@]}"; do
        key=$(basename "$(plan packages "$pkg" drvPath)")
        if out=$(recorded "$key" out) && nix path-info "$out" >/dev/null 2>&1; then
            echo "$pkg: published already, $out"
        elif ! publish "$pkg"; then
            left+=("$pkg")
            continue
        fi
        published+=("$(recorded "$key" out)")
    done
    [ ${#left[@]} -lt ${#todo[@]} ] || { echo "Can't publish ${left[*]}: their inputs aren't reNix's" >&2; exit 1; }
    todo=("${left[@]}")
    # Their dependents' cross builds, against the libraries just published
    [ ${#todo[@]} -eq 0 ] || evaluate
done

if [ ${#published[@]} -gt 0 ]; then
    step "Copying ${#published[@]} packages to $host"
    # Their references (glibc, Qt...) the tablet gets from cache.nixos.org
    nix copy --substitute-on-destination --to "$tablet" "${published[@]}"
fi

# The build trace entries, and the tablet's trust in this PC: TRUST, which
# the tablet's nix.conf includes (modules/base), lists the entries as a
# substituter and the keys of every PC that deployed to it. So the tablet
# uses them by itself too (after a garbage collection, outside a deploy).
step "Trusting this PC's key on $host"
# shellcheck disable=SC2029 # meant to expand here, on the PC
tar -C "$traces" -cf - . | ssh "$host" "mkdir -p $TRACES && tar -C $TRACES -xf -"
# shellcheck disable=SC2029
ssh "$host" "set -e
  keys=\$(sed -n 's/^extra-trusted-public-keys = //p' $TRUST 2>/dev/null || true)
  case \" \$keys \" in *' $pub '*) ;; *) keys=\"\$keys $pub\" ;; esac
  {
    echo '# Written by renix-deploy: the PCs that publish builds for this tablet'
    echo 'extra-substituters = file://$TRACES'
    echo \"extra-trusted-public-keys = \$(echo \$keys)\"
  } > $TRUST.new
  mv $TRUST.new $TRUST"

step "Copying the config to $host"
source=$(nix flake archive --json --to "$tablet" "$config" | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["path"])')

# (with the trust and reNix's binary cache)
switch "$source" "file://$TRACES $RENIX_CACHE_URL" "$pub $RENIX_CACHE_KEY"
