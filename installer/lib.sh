# Shared by install.sh and uninstall.sh. Sourced, not run.
#
# The tablet's / is read-only, and /etc is an overlay on a tmpfs, reset at
# every reboot. Anything that must survive a reboot (the /nix mountpoint,
# its boot unit) goes into the real root filesystem, written through a
# bind mount of / alone. That mount shows the real /etc beneath the
# overlay, which stays as it is, with the mounts nested in it (xovi's
# xochitl drop-in, dropbear's keys) untouched. An OS update replaces the
# root filesystem: re-run the installer afterwards.

STORE_DIR=/home/root/nix
UNIT=nix.mount
BASHRC=/home/root/.bashrc
BEGIN_MARK="# >>> reNix >>>"
END_MARK="# <<< reNix <<<"

log() { printf '\033[1m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

# The tablets suspend whenever no process holds a wake lock (the kernel's
# autosleep), even in the middle of a long job, until something wakes them
# again: Nix's evaluation would take tens of minutes. A lock times out by
# itself (in seconds), should the job die without releasing it.
wake_lock() { echo "$1 $(($2 * 1000000000))" > /sys/power/wake_lock 2>/dev/null || true; }
wake_unlock() { echo "$1" > /sys/power/wake_unlock 2>/dev/null || true; }

check_tablet() {
    [ "$(id -u)" -eq 0 ] || die "run this as root, on the tablet"
    [ "$(uname -m)" = aarch64 ] || die "this is for the reMarkable Paper Pro family (aarch64)"
    grep -q reMarkable /sys/devices/soc0/machine 2>/dev/null \
        || die "this doesn't look like a reMarkable"
}

# Where the real root filesystem is mounted while writable, between
# rootfs_open and rootfs_close
ROOTFS=

rootfs_open() {
    ROOTFS_WAS_RW=0
    grep -q ' / [^ ]* rw[ ,]' /proc/mounts && ROOTFS_WAS_RW=1
    [ "$ROOTFS_WAS_RW" = 1 ] || mount -o remount,rw / || die "can't remount / read-write"
    ROOTFS=$(mktemp -d /tmp/renix-rootfs.XXXXXX)
    mount --bind / "$ROOTFS" || { rootfs_close; die "can't bind-mount /"; }
    trap rootfs_close EXIT INT TERM
}

rootfs_close() {
    trap - EXIT INT TERM
    if [ -n "$ROOTFS" ]; then
        umount "$ROOTFS" 2>/dev/null
        rmdir "$ROOTFS" 2>/dev/null
        ROOTFS=
    fi
    sync
    if [ "${ROOTFS_WAS_RW:-0}" = 0 ]; then
        mount -o remount,ro / || warn "/ stayed read-write: remount it with 'mount -o remount,ro /'"
    fi
}

# Whether /nix and its enabled boot unit are on the real root filesystem.
# Checked through a bind mount of / rather than through /etc: the overlay
# can keep showing a file removed beneath it until the next reboot.
setup_in_place() {
    dir=$(mktemp -d /tmp/renix-check.XXXXXX)
    mount --bind / "$dir" || { rmdir "$dir"; return 1; }
    found=1
    [ -d "$dir/nix" ] && [ -f "$dir/etc/systemd/system/$UNIT" ] \
        && [ -L "$dir/etc/systemd/system/local-fs.target.wants/$UNIT" ] && found=0
    umount "$dir"
    rmdir "$dir"
    return $found
}

# install_boot_units DIR: puts DIR's units (from home-manager: their files
# are in the store) in /etc/systemd/system on the root filesystem, enabled
# for their WantedBy targets, and starts them, unless they're there already
install_boot_units() {
    [ -d "$1" ] || return 0
    changed=
    for unit in "$1"/*; do
        [ -e "$unit" ] || continue
        name=$(basename "$unit")
        wanted=$(sed -n 's/^WantedBy=//p' "$unit")
        if cmp -s "$unit" "/etc/systemd/system/$name" \
            && { [ -z "$wanted" ] || [ -L "/etc/systemd/system/$wanted.wants/$name" ]; }; then
            continue
        fi
        log "Installing the boot unit $name"
        [ -n "$changed" ] || rootfs_open
        cp "$unit" "$ROOTFS/etc/systemd/system/$name.new"
        mv "$ROOTFS/etc/systemd/system/$name.new" "$ROOTFS/etc/systemd/system/$name"
        for target in $wanted; do
            mkdir -p "$ROOTFS/etc/systemd/system/$target.wants"
            ln -sf "../$name" "$ROOTFS/etc/systemd/system/$target.wants/$name"
        done
        changed="$changed $name"
    done
    [ -n "$changed" ] || return 0
    rootfs_close
    systemctl daemon-reload
    for name in $changed; do
        systemctl restart "$name" || warn "couldn't start $name"
    done
}

nix_mounted() {
    grep -q ' /nix ' /proc/mounts
}

# Removes the marked reNix block from a file, if there
remove_block() {
    [ -f "$1" ] || return 0
    sed -i "/^$BEGIN_MARK\$/,/^$END_MARK\$/d" "$1"
}
