#!/bin/sh
# Installs Nix and home-manager on a reMarkable Paper Pro or Paper Pro Move.
# Run as root on the tablet, over SSH. Safe to re-run: after an OS update,
# re-running it restores /nix and its boot unit, and finds the rest in place.
#
#   install.sh [--nix-tarball FILE] [--config DIR] [--renix FLAKE] [--no-home-manager]
#
#   --nix-tarball FILE  Nix's official aarch64-linux tarball, already on the
#                       tablet, instead of downloading it
#   --config DIR        the home-manager config to use, or to create from
#                       reNix's template if it has no flake.nix
#                       (default: ~/.config/home-manager)
#   --renix FLAKE       where reNix is, for the template (default:
#                       github:cyprienruffino/reNix)
#   --no-home-manager   stop after installing Nix

set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/lib.sh"

# The tablets' Nix version (also the PC tooling's) and reNix's binary
# cache: ../nix.json
nix_json() { sed -n "s/.*\"$1\": *\"\([^\"]*\)\".*/\1/p" "$HERE/../nix.json"; }
NIX_VERSION=$(nix_json version)
NIX_SHA256=$(nix_json aarch64-linux-tarball-sha256)
NIX_STORE_PATH=$(nix_json aarch64-linux-store-path)
CACHE_URL=$(nix_json cache-url)
CACHE_KEY=$(nix_json cache-key)
[ -n "$NIX_VERSION" ] && [ -n "$NIX_SHA256" ] && [ -n "$NIX_STORE_PATH" ] && [ -n "$CACHE_URL" ] && [ -n "$CACHE_KEY" ] \
    || die "can't read $HERE/../nix.json"
NIX_URL=https://releases.nixos.org/nix/nix-$NIX_VERSION/nix-$NIX_VERSION-aarch64-linux.tar.xz

TARBALL=
CONFIG=/home/root/.config/home-manager
RENIX=github:cyprienruffino/reNix
HOME_MANAGER=1

while [ $# -gt 0 ]; do
    case "$1" in
        --nix-tarball) TARBALL=$2; shift 2 ;;
        --config) CONFIG=$2; shift 2 ;;
        --renix) RENIX=$2; shift 2 ;;
        --no-home-manager) HOME_MANAGER=0; shift ;;
        -h|--help) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) die "unknown option: $1 (see --help)" ;;
    esac
done

# Awake until done (lib.sh), two hours at most
wake_lock renix-install 7200

check_tablet
export HOME=/home/root USER=root

# 1. The store, in /home, which OS updates leave alone
mkdir -p "$STORE_DIR"

# 2. The mountpoint and its boot unit, on the root filesystem: lost at each
#    OS update, restored by re-running this
if setup_in_place; then
    log "/nix and its boot unit are in place"
else
    log "Creating /nix and its boot unit on the root filesystem"
    rootfs_open
    mkdir -p "$ROOTFS/nix"
    cat > "$ROOTFS/etc/systemd/system/$UNIT" <<EOF
# reNix: the Nix store, kept in /home (which OS updates leave alone)
[Unit]
Description=Nix store (reNix)
RequiresMountsFor=$STORE_DIR

[Mount]
What=$STORE_DIR
Where=/nix
Type=none
Options=bind

[Install]
WantedBy=local-fs.target
EOF
    mkdir -p "$ROOTFS/etc/systemd/system/local-fs.target.wants"
    ln -sf "../$UNIT" "$ROOTFS/etc/systemd/system/local-fs.target.wants/$UNIT"
    rootfs_close
fi

if nix_mounted; then
    log "/nix is mounted"
else
    log "Mounting /nix"
    mount --bind "$STORE_DIR" /nix
fi

# 3. Nix itself, single-user as root (no daemon, no nixbld build users).
#    Its settings come from the environment until home-manager writes
#    ~/.config/nix/nix.conf (modules/base), so there's no file in its way:
#    reNix's binary cache, where CI puts what reNix and the apps build.
#    fetch-closure: the config takes Nix itself by its store path
#    (modules/base), and home-manager then manages it.
NIX_SETTINGS="build-users-group =
experimental-features = nix-command flakes fetch-closure
extra-substituters = $CACHE_URL
extra-trusted-public-keys = $CACHE_KEY"
export NIX_CONFIG="$NIX_SETTINGS"

if [ -x /home/root/.nix-profile/bin/nix ] || [ -x /nix/var/nix/profiles/default/bin/nix ]; then
    log "Nix is installed"
else
    log "Installing Nix $NIX_VERSION"
    WORK=$(mktemp -d /home/root/.renix-install.XXXXXX)
    if [ -z "$TARBALL" ]; then
        TARBALL=$WORK/nix.tar.xz
        wget -q -O "$TARBALL" "$NIX_URL" || die "can't download $NIX_URL"
    fi
    echo "$NIX_SHA256  $TARBALL" | sha256sum -c -s \
        || die "$TARBALL isn't Nix $NIX_VERSION's aarch64-linux tarball (wrong checksum)"
    tar -xJf "$TARBALL" -C "$WORK"
    # The build the config then takes over (nix.json)
    [ -d "$WORK/nix-$NIX_VERSION-aarch64-linux/store/${NIX_STORE_PATH#/nix/store/}" ] \
        || die "the tarball doesn't hold $NIX_STORE_PATH (nix.json)"
    "$WORK/nix-$NIX_VERSION-aarch64-linux/install" \
        --no-daemon --no-modify-profile --no-channel-add --yes 2>&1 \
        | grep -v -e "not supported by this script" -e "multi-user installation is possible" || true
    rm -rf "$WORK"
    [ -x /home/root/.nix-profile/bin/nix ] || die "Nix's installer failed"
fi

# 4. Nix (and home-manager's variables) in every shell: reTerm and SSH both
#    read ~/.bashrc
remove_block "$BASHRC"
cat >> "$BASHRC" <<EOF
$BEGIN_MARK
[ -e /home/root/.nix-profile/etc/profile.d/nix.sh ] && . /home/root/.nix-profile/etc/profile.d/nix.sh
[ -e /home/root/.nix-profile/etc/profile.d/hm-session-vars.sh ] && . /home/root/.nix-profile/etc/profile.d/hm-session-vars.sh
$END_MARK
EOF
. /home/root/.nix-profile/etc/profile.d/nix.sh

if [ "$HOME_MANAGER" = 0 ]; then
    # Without home-manager, the settings need a file of their own
    if [ ! -e /home/root/.config/nix/nix.conf ]; then
        mkdir -p /home/root/.config/nix
        printf '%s\n' "$NIX_SETTINGS" > /home/root/.config/nix/nix.conf
    fi
    log "Done: Nix $(nix --version | cut -d' ' -f3) is installed"
    wake_unlock renix-install
    exit 0
fi

# 5. home-manager, with the user's config, or a new one from reNix's template
if [ ! -f "$CONFIG/flake.nix" ]; then
    log "Creating a home-manager config in $CONFIG, from reNix's template"
    mkdir -p "$CONFIG"
    (cd "$CONFIG" && nix flake init -t "$RENIX#tablet")
    if [ "$RENIX" != github:cyprienruffino/reNix ]; then
        sed -i "s|github:cyprienruffino/reNix|$RENIX|" "$CONFIG/flake.nix"
    fi
fi

log "Switching to the home-manager config in $CONFIG"
nix run "$CONFIG#home-manager" -- switch --flake "$CONFIG" -b renix-backup

# 6. The boot units the config asks for (tripletap's...), on the root
#    filesystem like /nix's: also lost at each OS update
install_boot_units /home/root/.local/share/renix/boot-units

wake_unlock renix-install
log "Done. Open a new shell (or run '. ~/.bashrc'), then: home-manager switch"
