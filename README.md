# reNix

Nix and [home-manager](https://github.com/nix-community/home-manager) for
the reMarkable Paper Pro and Paper Pro Move: declare everything you add to
your tablet in one configuration, switch to it, and roll back.

This is a pet project for people who already use Nix. To install apps and
extensions, most people should use [Vellum](https://github.com/vellum-dev/vellum-cli)
or [ReManager](https://remanager.io/).

## Features

- **One configuration** for AppLoad apps, xovi and its extensions, QML
  patches, command-line tools, and their settings.
- **Vellum's packages** by name, built from their Vellum recipes.
- **Anything from nixpkgs**: git, a compiler, Claude Code...
- **Generations**: switch from the tablet or from a PC, and roll back.
- **A binary cache**: the tablet downloads what reNix builds instead of
  compiling it.
- **Deploying from a PC**: your own apps are cross-compiled on the PC.
- **Lives in `/home`**: reMarkable's system is left alone, and survives
  reboots and OS updates.

## Install

You need a tablet in developer mode, with root SSH access. Copy this repo
to the tablet, then run, on the tablet:

```sh
reNix/installer/install.sh
```

It installs Nix (its store is in `/home/root/nix`, mounted on `/nix` at
boot), then creates a configuration in `~/.config/home-manager` and
switches to it. Use `--config DIR` to start from your own.

**After an OS update, run the installer again**: the update removes `/nix`
and its boot unit, the only changes to the system partition.

To uninstall: `reNix/installer/uninstall.sh`. With `--purge`, it also
removes the store and everything home-manager placed.

## Use

Your configuration is a flake with reNix as an input. To start one on a
PC:

```sh
nix flake init -t github:cyprienruffino/reNix
```

A configuration looks like this:

```nix
{
  # AppLoad apps, from their source or any app folder
  remarkable.appload.apps.myapp.src = inputs.myapp;

  # xovi, AppLoad, and starting xovi by pressing the power button 3 times
  remarkable.xovi = {
    enable = true;
    extensions = { appload = { }; qt-resource-rebuilder = { }; };
    tripletap.enable = true;
  };

  # Vellum's packages, by name
  remarkable.vellum.packages = [ "rm-shot" "bluetooth-settings" ];

  # Anything from nixpkgs
  home.packages = [ pkgs.git ];
}
```

- **Switch** with `home-manager switch` on the tablet, then tap **Reload**
  in AppLoad's menu for new apps.
- **Extensions** load when xochitl starts: after a switch that changes
  them, run `~/xovi/start`. It restarts xochitl, so reNix never runs it for
  you, and never starts xovi at boot.
- **Roll back**: `home-manager generations` lists the earlier ones.
- **Update** everything, Nix included: `nix flake update`, then switch.

Some apps have reNix options of their own: see the README of
[Locale settings](https://github.com/cyprienruffino/locale-settings)
(`remarkable.localeSettings`),
[remarkable-sync-anything](https://github.com/cyprienruffino/remarkable-sync-anything)
(`remarkable.syncAnything`) and the
[rmfakecloud installer](https://github.com/cyprienruffino/rmfakecloud-installer)
(`remarkable.rmfakecloud`).

## Deploying from a PC

Keep your configuration on a PC (Linux or macOS, with
[Nix](https://nixos.org/download/) and flakes enabled), and switch a tablet
to it from there:

```sh
nix run github:cyprienruffino/reNix#deploy -- --host root@10.11.99.1 --config .
```

Mark your own apps `remarkable.packages.myapp.deploy = true` to have the PC
cross-compile them, which is much faster than building on the tablet.
`--gc` collects garbage on the tablet instead.

## More

- [docs/reference.md](docs/reference.md): AppLoad apps and xovi in detail,
  Vellum packages, the binary cache, deploying, packaging an app.
- [docs/design.md](docs/design.md): how it works, and why.

## Licence

MIT.
