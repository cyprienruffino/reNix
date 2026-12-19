#!/bin/sh
# Removes reNix's changes to the tablet's system: the /nix mountpoint and its
# boot unit, and the lines in ~/.bashrc. The store and the home-manager
# setup stay in /home, so install.sh can bring everything back.
#
#   uninstall.sh [--purge]
#
#   --purge  also remove everything home-manager placed, then the Nix store
#            and Nix's state. The home-manager config itself
#            (~/.config/home-manager) is kept.

set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/lib.sh"

PURGE=0
case "${1:-}" in
    --purge) PURGE=1 ;;
    "") ;;
    -h|--help) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown option: $1 (see --help)" ;;
esac

check_tablet
export HOME=/home/root USER=root

if [ "$PURGE" = 1 ] && nix_mounted && [ -x /home/root/.nix-profile/bin/home-manager ]; then
    log "Removing what home-manager placed"
    yes | /home/root/.nix-profile/bin/home-manager uninstall >/dev/null || warn "home-manager uninstall failed"
fi

if nix_mounted; then
    log "Unmounting /nix"
    if ! umount /nix 2>/dev/null; then
        users=$(grep -l ' /nix/' /proc/[0-9]*/maps 2>/dev/null | cut -d/ -f3 \
            | while read -r pid; do cat "/proc/$pid/comm" 2>/dev/null; done | sort -u | xargs)
        die "/nix is in use${users:+ by: $users}. Close them (for xochitl: ~/xovi/start), then retry"
    fi
fi

log "Removing /nix and its boot unit from the root filesystem"
rootfs_open
rm -f "$ROOTFS/etc/systemd/system/local-fs.target.wants/$UNIT" "$ROOTFS/etc/systemd/system/$UNIT"
[ -d "$ROOTFS/nix" ] && rmdir "$ROOTFS/nix"
rootfs_close

log "Removing reNix's lines from $BASHRC"
remove_block "$BASHRC"

if [ "$PURGE" = 1 ]; then
    log "Removing the Nix store and Nix's state"
    rm -rf "$STORE_DIR" /home/root/.nix-profile /home/root/.nix-defexpr \
        /home/root/.nix-channels /home/root/.local/state/nix \
        /home/root/.local/state/home-manager /home/root/.cache/nix
    rm -f /home/root/.config/nix/nix.conf
fi

log "Done"
