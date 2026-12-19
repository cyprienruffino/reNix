# reNix

Nix and [home-manager](https://github.com/nix-community/home-manager) on the
reMarkable Paper Pro and Paper Pro Move. Declare what your tablet runs (apps,
xovi extensions, tools), then install, remove and roll back from the tablet
itself, or build on a PC and push.

Status: early. The installer works. Modules for AppLoad apps and xovi are
next. See [docs/design.md](docs/design.md).

## Installing

On the tablet, as root (over SSH), with a copy of this repo:

```sh
installer/install.sh
```

It:

1. keeps the Nix store in `/home/root/nix`, which OS updates leave alone,
   bind-mounted on `/nix` at boot;
2. installs Nix single-user, as root, from the official release;
3. adds Nix to `~/.bashrc`, so it works in reTerm and over SSH;
4. creates a home-manager config in `~/.config/home-manager` from
   [the template](templates/tablet), unless you have one (`--config DIR`),
   and switches to it.

The only change to reMarkable's own system is the `/nix` folder and its boot
unit, on the root filesystem. **After an OS update, run the installer
again.** The update removes both, and the installer restores them in
seconds; everything else is still in `/home`.

`installer/uninstall.sh` takes those away again. `--purge` also removes the
store and everything home-manager placed.

## Using it

Edit your config (`~/.config/home-manager`, or wherever you keep it), then:

```sh
home-manager switch
home-manager generations   # and roll back to an earlier one if needed
```

Your config is yours: a flake with reNix as an input, split into modules
like any home-manager configuration. It can be a plain folder on the tablet,
or a git repo you also build from a PC (aarch64, natively or under QEMU) and
push with `nix copy`.

## Licence

MIT.
