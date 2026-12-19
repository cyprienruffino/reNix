# renix-deploy: builds a tablet's home-manager configuration here (on a PC,
# aarch64 under QEMU), copies it to the tablet and activates it there. The
# tablet builds nothing and needs no copy of the config.
#
#   renix-deploy --host root@TABLET [--config DIR] [--name NAME]
#
#   --host HOST    the tablet, over SSH (root@10.11.99.1 over USB)
#   --config DIR   the config flake (default: the current directory)
#   --name NAME    its homeConfigurations entry (default: root)

usage() {
    cat <<'USAGE'
Builds a tablet's home-manager configuration here, copies it to the tablet
and activates it there. The tablet builds nothing and needs no copy of the
config.

  renix-deploy --host root@TABLET [--config DIR] [--name NAME]

  --host HOST    the tablet, over SSH (root@10.11.99.1 over USB)
  --config DIR   the config flake (default: the current directory)
  --name NAME    its homeConfigurations entry (default: root)
USAGE
}

host=
config=.
name=root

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

echo "==> Building $config#homeConfigurations.$name"
generation=$(nix build --no-link --print-out-paths "$config#homeConfigurations.\"$name\".activationPackage")

echo "==> Copying it to $host"
# A non-interactive SSH shell on the tablet has no Nix on its PATH
nix copy --to "ssh://$host?remote-program=/home/root/.nix-profile/bin/nix-store" "$generation"

echo "==> Activating it on $host"
# shellcheck disable=SC2029 # the path is meant to expand here, on the PC
ssh "$host" "$generation/activate"
