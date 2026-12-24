# rmfakecloud-installer: switches a tablet between reMarkable's cloud and an
# rmfakecloud server, by setting up (or removing) three things on the root
# filesystem:
#
# - the rmfakecloud-proxy service, enabled at boot: an HTTPS proxy on
#   127.0.0.1:443, which sends what xochitl addresses to reMarkable's
#   servers to the rmfakecloud server (its config, from reNix's
#   remarkable.rmfakecloud options, names it);
# - /etc/hosts entries, which point reMarkable's servers' names at it;
# - a CA, generated here, that signed the proxy's certificate for those
#   names, in the system's trusted CAs.
#
# Each is written onto the root filesystem through a bind mount of / (it
# lasts until the next OS update), and through the /etc overlay (it applies
# now). Switching also restarts xochitl, and sets the cloud being left's
# sign-in and sync state aside, restoring them when switching back: the
# cloud switched to never sees the other's tree, so nothing looks deleted
# to either. Documents are also marked as not synced (the older sync
# protocol's flag), as rmfakecloud's own installer does.
#
#   rmfakecloud-installer status     JSON: the cloud in use, and what's set up
#   rmfakecloud-installer on         switch to rmfakecloud (again, after an OS update)
#   rmfakecloud-installer off        switch back to reMarkable's cloud
#   rmfakecloud-installer restart    restart the proxy (after a change of its config)
#
# Run by the rmfakecloud-installer AppLoad app, or over SSH, as root.

PATH="@runtimePath@:/usr/sbin:/usr/bin:/sbin:/bin"
# shellcheck source=/dev/null
. @lib@

APP=/home/root/xovi/exthome/appload/rmfakecloud-installer
CONFIG=/home/root/.config/rmfakecloud-installer/proxy.yaml
STATE=/home/root/.local/state/rmfakecloud-installer
XOCHITL_CONF=/home/root/.config/remarkable/xochitl.conf
DOCUMENTS=/home/root/.local/share/remarkable/xochitl
USER_AUTH=/home/root/.local/share/remarkable/user-auth
SERVICE=rmfakecloud-proxy.service
CA_NAME=rmfakecloud-installer.crt
HOSTS_BEGIN="# >>> rmfakecloud-installer >>>"
HOSTS_END="# <<< rmfakecloud-installer <<<"
# reMarkable's servers' names, as rmfakecloud-proxy's own installer lists them
SERVERS="
hwr-production-dot-remarkable-production.appspot.com
service-manager-production-dot-remarkable-production.appspot.com
local.appspot.com
my.remarkable.com
ping.remarkable.com
internal.cloud.remarkable.com
eu.tectonic.remarkable.com
backtrace-proxy.cloud.remarkable.engineering
dev.ping.remarkable.com
dev.tectonic.remarkable.com
dev.internal.cloud.remarkable.com
eu.internal.tctn.cloud.remarkable.com
webapp-prod.cloud.remarkable.engineering
"

unit() {
    cat <<EOF
[Unit]
Description=rmfakecloud-proxy, set up by rmfakecloud-installer
RequiresMountsFor=/home /nix
After=network.target

[Service]
ExecStart=$APP/backend/rmfakecloud-proxy -c $CONFIG
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF
}

hosts_block() {
    echo "$HOSTS_BEGIN"
    for name in $SERVERS; do echo "127.0.0.1 $name"; done
    echo "$HOSTS_END"
}

# The CA and the proxy's certificate, signed by it for reMarkable's servers'
# names: generated once, on the tablet (their keys never leave it)
certificates() {
    [ -f "$STATE/proxy.bundle.crt" ] && [ -f "$STATE/proxy.key" ] && [ -f "$STATE/ca.crt" ] && return 0
    log "Generating the CA and the proxy's certificate"
    mkdir -p "$STATE"
    chmod 700 "$STATE"
    (
        cd "$STATE" || exit 1
        umask 077
        cat > csr.conf <<EOF
[ req ]
default_bits = 2048
distinguished_name = dn
prompt = no
[ dn ]
CN = *.appspot.com
[ san ]
subjectAltName = DNS:*.appspot.com, DNS:*.remarkable.com, DNS:*.cloud.remarkable.com, DNS:*.cloud.remarkable.engineering, DNS:*.internal.cloud.remarkable.com, DNS:*.tectonic.remarkable.com, DNS:*.ping.remarkable.com, DNS:*.internal.tctn.cloud.remarkable.com
basicConstraints = CA:FALSE
EOF
        openssl genrsa -out ca.key 2048 2>/dev/null
        openssl req -new -x509 -sha256 -key ca.key -out ca.crt -days 3650 -subj "/CN=rmfakecloud-installer"
        openssl genrsa -out proxy.key 2048 2>/dev/null
        openssl req -new -sha256 -config csr.conf -key proxy.key -out proxy.csr
        openssl x509 -req -sha256 -in proxy.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
            -out proxy.crt -days 3650 -extfile csr.conf -extensions san 2>/dev/null
        cat proxy.crt ca.crt > proxy.bundle.crt
        chmod 644 ca.crt
    ) || die "couldn't generate the certificates"
}

# etc ROOT on|off: the service and /etc/hosts' entries, under ROOT (the root
# filesystem's bind mount, or / for the overlay); idempotent
etc() {
    root=$1
    units=$root/etc/systemd/system
    if [ "$2" = on ]; then
        unit > "$units/$SERVICE.new" && mv "$units/$SERVICE.new" "$units/$SERVICE"
        mkdir -p "$units/multi-user.target.wants"
        ln -sfn "../$SERVICE" "$units/multi-user.target.wants/$SERVICE"
    else
        rm -f "$units/multi-user.target.wants/$SERVICE" "$units/$SERVICE"
    fi
    hosts=$(sed "/^$HOSTS_BEGIN\$/,/^$HOSTS_END\$/d" "$root/etc/hosts")
    { printf '%s\n' "$hosts"; [ "$2" = on ] && hosts_block; } > "$root/etc/hosts.new"
    cat "$root/etc/hosts.new" > "$root/etc/hosts"
    rm -f "$root/etc/hosts.new"
}

system() {
    rootfs_open
    etc "$ROOTFS" "$1"
    etc / "$1"
    # The CA: /usr isn't under the overlay. update-ca-certificates rebuilds
    # /etc/ssl/certs in the overlay; the same folder then goes onto the root
    # filesystem
    if [ "$1" = on ]; then
        mkdir -p /usr/local/share/ca-certificates
        cp "$STATE/ca.crt" "/usr/local/share/ca-certificates/$CA_NAME"
    else
        rm -f "/usr/local/share/ca-certificates/$CA_NAME"
    fi
    update-ca-certificates --fresh >/dev/null 2>&1 || warn "update-ca-certificates failed"
    rm -rf "$ROOTFS/etc/ssl/certs.new" "$ROOTFS/etc/ssl/certs.old"
    if cp -a /etc/ssl/certs "$ROOTFS/etc/ssl/certs.new" \
        && mv "$ROOTFS/etc/ssl/certs" "$ROOTFS/etc/ssl/certs.old" \
        && mv "$ROOTFS/etc/ssl/certs.new" "$ROOTFS/etc/ssl/certs"; then
        rm -rf "$ROOTFS/etc/ssl/certs.old"
    else
        warn "couldn't copy the trusted CAs onto the root filesystem"
    fi
    # The overlay keeps files removed beneath it in its cache, which would
    # keep / from going read-only again
    sync
    echo 2 > /proc/sys/vm/drop_caches
    rootfs_close
    systemctl daemon-reload
}

# What's on the root filesystem: all|some|none of the three
installed() {
    dir=$(mktemp -d /tmp/rmfakecloud-check.XXXXXX)
    mount --bind / "$dir" || { rmdir "$dir"; echo unknown; return; }
    n=0
    [ -f "$dir/etc/systemd/system/$SERVICE" ] && [ -L "$dir/etc/systemd/system/multi-user.target.wants/$SERVICE" ] && n=$((n + 1))
    grep -qx "$HOSTS_BEGIN" "$dir/etc/hosts" && n=$((n + 1))
    [ -f "$dir/usr/local/share/ca-certificates/$CA_NAME" ] && n=$((n + 1))
    umount "$dir"
    rmdir "$dir"
    case $n in 3) echo all ;; 0) echo none ;; *) echo some ;; esac
}

cloud() { cat "$STATE/cloud" 2>/dev/null || echo remarkable; }

# swap_cloud FROM TO: sets FROM's sign-in and sync state aside, and restores
# TO's (none: signed out, never synced). The sign-in: xochitl.conf's tokens
# and user-auth/; the sync state: the documents' .tree, the tree last synced
# with that cloud, without which nothing looks deleted on either side
swap_cloud() {
    aside=$STATE/clouds/$1
    back=$STATE/clouds/$2
    mkdir -p "$STATE/clouds"
    chmod 700 "$STATE" "$STATE/clouds"
    rm -rf "$aside"
    mkdir -m 700 "$aside"
    grep -E '^(devicetoken|UserToken)=' "$XOCHITL_CONF" > "$aside/tokens" || true
    chmod 600 "$aside/tokens"
    sed -i '/^devicetoken=/d; /^UserToken=/d' "$XOCHITL_CONF"
    [ -e "$USER_AUTH" ] && mv "$USER_AUTH" "$aside/user-auth"
    [ -e "$DOCUMENTS/.tree" ] && mv "$DOCUMENTS/.tree" "$aside/tree"
    if [ -d "$back" ]; then
        if [ -s "$back/tokens" ]; then
            tokens=$(cat "$back/tokens")
            awk -v tokens="$tokens" '{ print } /^\[General\]$/ { print tokens }' "$XOCHITL_CONF" > "$XOCHITL_CONF.new"
            cat "$XOCHITL_CONF.new" > "$XOCHITL_CONF"
            rm -f "$XOCHITL_CONF.new"
        fi
        [ -e "$back/user-auth" ] && mv "$back/user-auth" "$USER_AUTH"
        [ -e "$back/tree" ] && mv "$back/tree" "$DOCUMENTS/.tree"
        rm -rf "$back"
    fi
}

# switch_cloud TO: with xochitl stopped
switch_cloud() {
    from=$(cloud)
    log "Stopping xochitl"
    systemctl stop xochitl
    if [ "$from" != "$1" ]; then
        log "Switching the sign-in and sync state from $from to $1"
        swap_cloud "$from" "$1"
        log "Marking the documents as not synced"
        grep -lE '"synced": ?true' "$DOCUMENTS"/*.metadata 2>/dev/null \
            | xargs -r sed -i -E 's/"synced": ?true/"synced": false/'
        echo "$1" > "$STATE/cloud"
    fi
    log "Starting xochitl"
    systemctl start xochitl
}

json() { printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }

status() {
    url=$(sed -n 's/^upstream: *//p' "$CONFIG" 2>/dev/null | tr -d "\"'")
    signedIn=false
    grep -q '^devicetoken=.' "$XOCHITL_CONF" 2>/dev/null && signedIn=true
    printf '{"cloud":%s,"installed":%s,"proxy":%s,"url":%s,"signedIn":%s}\n' \
        "$(json "$(cloud)")" "$(json "$(installed)")" \
        "$(json "$(systemctl is-active $SERVICE 2>/dev/null)")" "$(json "$url")" "$signedIn"
}

check_tablet
case ${1:-} in
    status) status ;;
    on)
        [ -f "$CONFIG" ] || die "no config at $CONFIG: enable remarkable.rmfakecloud in reNix"
        certificates
        log "Setting up the proxy, /etc/hosts and the CA"
        system on
        systemctl restart $SERVICE || warn "the proxy didn't start"
        switch_cloud rmfakecloud
        log "rmfakecloud is set up"
        ;;
    off)
        systemctl disable --now $SERVICE >/dev/null 2>&1 || true
        log "Removing the proxy, /etc/hosts entries and the CA"
        system off
        switch_cloud remarkable
        log "Back on reMarkable's cloud"
        ;;
    restart) systemctl restart $SERVICE ;;
    *) echo "usage: rmfakecloud-installer status|on|off|restart" >&2; exit 2 ;;
esac
