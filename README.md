# reNix

Nix and [home-manager](https://github.com/nix-community/home-manager) on the
reMarkable Paper Pro and Paper Pro Move. Declare what your tablet runs (apps,
xovi extensions, tools), then install, remove and roll back from the tablet
itself, or build on a PC and push.

Status: early. The installer, our apps, reTerm and xovi extensions work.
See [docs/design.md](docs/design.md).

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

### AppLoad apps

```nix
remarkable.appload.apps.dice.enable = true;          # one of reNix's apps
remarkable.appload.apps.myapp.package = myPackage;   # any app folder
```

Each app is linked into `~/xovi/exthome/appload/<name>`. Tap Reload in
AppLoad's menu after a switch. reNix's apps: `dice`, `rechords`,
`rescoreable` and `recrossable`, built from their latest sources by
`reNix.lib.mkAppLoadApp`, which also packages any AppLoad app built with
CMake the same way.

An app folder you installed by hand is moved aside to
`~/.local/state/renix/replaced/` the first time reNix installs one of the same
name. It's never deleted, since some apps keep their settings inside it, but
it isn't put back either if you later roll back past that switch. Apps' data
elsewhere (`~/.local/share/<app>`...) is never touched.

### reTerm

```nix
programs.reterm = {
  enable = true;
  settings = { keymap = "auto"; auto-refresh = 1024; };  # its config.toml
};
```

Without `settings`, reTerm writes its own default config on its first start.

### xovi extensions

```nix
remarkable.xovi.extensions.rm-sdk.enable = true;      # one of reNix's
remarkable.xovi.extensions.other.package = myExt;     # $out/other.so
```

Each extension is linked into `~/xovi/extensions.d/<name>.so`. xovi loads
extensions when xochitl starts, so after a switch that changes one, run
`~/xovi/start`. That restarts xochitl and closes what's open, which is why
reNix never does it for you. `reNix.lib`'s `mkXoviExtension` builds an
extension against the tablet's Qt version.

xovi itself and AppLoad are still installed the usual way, by hand or with
Vellum. reNix only adds to them, for now.

### Deploying from a PC

A PC can build a tablet's configuration and push it, so the tablet compiles
nothing:

```sh
nix run github:cyprienruffino/reNix#deploy -- --host root@10.11.99.1 --config .
```

The PC builds for aarch64, natively or under QEMU
(`boot.binfmt.emulatedSystems = [ "aarch64-linux" ];` on NixOS). Builds are
the same either way, so what the PC pushes is exactly what the tablet would
have built from the same config.

### Your config

Your config is yours: a flake with reNix as an input, split into modules
like any home-manager configuration. It can be a plain folder on the tablet,
or a git repo you also build from a PC (aarch64, natively or under QEMU) and
push with `nix copy`.

## Licence

MIT.
