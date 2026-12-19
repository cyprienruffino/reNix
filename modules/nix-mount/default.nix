# Warns at each switch if /nix won't be mounted after the next reboot. An
# OS update replaces the root filesystem, and its boot unit with it:
# re-running reNix's installer restores it.
{ lib, ... }:

{
  home.activation.renixNixMount = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -f /etc/systemd/system/nix.mount ] \
      || [ ! -L /etc/systemd/system/local-fs.target.wants/nix.mount ]; then
      warnEcho "/nix's boot unit is missing (after an OS update?): it won't be mounted after a reboot. Re-run reNix's installer."
    fi
  '';
}
