# reNix

Nix and [home-manager](https://github.com/nix-community/home-manager) for
the reMarkable Paper Pro and Paper Pro Move.

Declare everything you add to your tablet in one configuration: AppLoad
apps, xovi and its extensions, QML patches, command-line tools, and their
settings. Switch to it from the tablet or from a PC, and roll back to any
earlier generation. reMarkable's own system is left alone: reNix lives in
`/home`, and survives reboots and OS updates.

- **AppLoad apps**, built from their sources.
- **xovi, AppLoad and popular extensions**, built from their upstream
  sources ([the catalogue](#the-catalogue)).
- **Anything from nixpkgs**: git, a compiler, Claude Code...
- **A binary cache**: what reNix builds comes ready-made, so the tablet
  doesn't compile.
- **Deploying from a PC**: an app you're working on is cross-compiled on
  the PC, and the tablet uses that build as its own.

Status: early, in daily use on both models. [docs/design.md](docs/design.md)
explains how it works.

## Installing

You need root SSH access to the tablet (developer mode), from a PC with any
system. Copy this repo to the tablet, then run, on the tablet:

```sh
reNix/installer/install.sh
```

The installer:

1. keeps the Nix store in `/home/root/nix`, bind-mounted on `/nix` at
   boot;
2. installs Nix single-user, as root, from its official release;
3. adds Nix to `~/.bashrc`;
4. creates a home-manager configuration in `~/.config/home-manager` from
   [the template](templates/tablet), unless you give yours (`--config
   DIR`), and switches to it.

The `/nix` folder and its boot unit are the only changes to the system
partition. **After an OS update, run the installer again**: the update
removes them, and the installer puts them back in seconds. Everything else
is in `/home`, untouched.

`installer/uninstall.sh` removes them; with `--purge`, also the store and
everything home-manager placed.

## Your configuration

A flake with reNix as an input, split into home-manager modules: `home/`
for what all your tablets share, `hosts/<tablet>/` for each one's own.
Keep it on the tablet, or in a git repo on a PC. To start one elsewhere:

```sh
nix flake init -t github:cyprienruffino/reNix
```

Apply changes with `home-manager switch` on the tablet, or from a PC (see
[Deploying from a PC](#deploying-from-a-pc)). `home-manager generations`
lists the earlier ones, to roll back to.

Nix itself is one of the configuration's packages: updating reNix
(`nix flake update reNix`) updates it, like everything else. A tablet whose
`nix.conf` predates this (no `fetch-closure` in its `experimental-features`)
needs it for its first switch on the tablet:
`NIX_CONFIG='extra-experimental-features = fetch-closure' home-manager switch`.
`renix-deploy` needs nothing.

### AppLoad apps

```nix
remarkable.appload.apps = {
  rechords.src = inputs.rechords;   # built from its source
  myapp.package = myPackage;        # or any app folder
};
```

An app's source is usually a flake input (`flake = false` if it isn't a
flake). reNix builds it with the `package.nix` at its root, or as a plain
CMake app without one. Each app is linked into
`~/xovi/exthome/appload/<name>`: tap Reload in AppLoad's menu after a
switch. Apps' data (`~/.local/share/<app>`...) is never touched.

### xovi, extensions and QML patches

```nix
remarkable.xovi = {
  enable = true;
  extensions = {
    appload = { };                  # from the catalogue
    qt-resource-rebuilder = { };
    xochitl-helpers.src = inputs.xochitl-helpers;   # from its source
  };
  patches = [ "bluetooth-settings" ];   # QML patches, from the catalogue
  tripletap.enable = true;          # press the power button 3 times to start xovi
  tripletap.settings.TRIGGER_ACTION = "toggle";
  scripts.pre-start.my-hook = "${myHook}/bin/my-hook";   # run by ~/xovi/start
};
```

xovi loads extensions when xochitl starts: after a switch that changes
them, run `~/xovi/start`. It restarts xochitl, closing what's open, so
reNix never runs it for you. A switch also warns about what needs doing by
hand: rebuilding qt-resource-rebuilder's hashtab after an OS update
(`~/xovi/rebuild_hashtable`), a QML patch written for another OS version,
or tripletap's boot unit missing after an OS update (re-run the installer).

### The catalogue

Built from their upstream sources at pinned releases, and cached:

| | |
| --- | --- |
| [xovi](https://github.com/asivery/xovi) | xovi itself, and its `start`, `stock` and `debug` scripts |
| [AppLoad](https://github.com/asivery/rm-appload) | with its qtfb shims |
| [asivery's extensions](https://github.com/asivery/rm-xovi-extensions) | qt-resource-rebuilder, framebuffer-spy, xovi-message-broker, qt-command-executor |
| [literm](https://github.com/asivery/rm-literm) | a terminal inside xochitl |
| rmitchellscott's extensions | [rm-shot](https://github.com/rmitchellscott/rm-shot), [rm-stylus](https://github.com/rmitchellscott/rm-stylus), [rm-pdfium](https://github.com/rmitchellscott/rm-pdfium) |
| QML patches | [bluetooth-settings](https://github.com/rmitchellscott/xovi-bluetoothsettings) (its release files) |
| [tripletap](https://github.com/rmitchellscott/xovi-tripletap) | starts xovi from the power button |

A switch checks that what an extension needs is there too: rm-shot needs
framebuffer-spy, QML patches need qt-resource-rebuilder.

### Vellum packages

Anything else packaged for [Vellum](https://vellum.delivery), reMarkable's
package manager, installs by name, built from its own recipe (its
VELBUILD), as Vellum's maintainers keep it up to date:

```nix
remarkable.vellum.packages = [ "ghostbuster" "quicksettings-clock-serif" ];
```

Their dependencies come along, except what reNix itself provides (xovi,
qt-resource-rebuilder...): a switch says what to enable for them. Their
hooks run as Vellum runs them. After a switch that changes xovi's files,
run `~/xovi/start`. Not supported yet: packages that compile code, and
packages with files outside `/home/root`. reNix pins Vellum's recipes:
updating reNix updates them.

### Files that were already there

When your configuration manages a file that something else put there (by
hand, or another package manager), the switch moves the old one to
`~/.local/state/renix/replaced/` rather than refusing to switch. Nothing is
deleted.

Files your configuration writes are read-only on the tablet: an app that
saves its own settings can't change them any more; your configuration
does.

### Old generations

A switch keeps the last 5 generations (`remarkable.keepGenerations`). Nix
deletes what they no longer use by itself when free space drops below
3 GiB; `renix-deploy --gc` (below) does it right away.

## The binary cache

Everything reNix builds is cached on
[renix.cachix.org](https://renix.cachix.org), which every tablet's
`nix.conf` lists, so a switch downloads it rather than compiling. CI fills
it on arm64 runners: reNix's workflow builds the catalogue, and an app's
repo can build its app with reNix's reusable workflow,
[package.yml](.github/workflows/package.yml).

For the cache to apply, your configuration's nixpkgs must follow reNix's
(`nixpkgs.follows = "reNix/nixpkgs"`, as in the template), and its lock
must have the latest commits: `nix flake update`.

## Deploying from a PC

Instead of switching on the tablet, you can keep your configuration on a
PC, Linux or macOS, and deploy it from there. The PC needs
[Nix](https://nixos.org/download/), which installs on any Linux
distribution and on macOS, with flakes enabled
(`experimental-features = nix-command flakes` in `~/.config/nix/nix.conf`).
Then `renix-deploy` switches a tablet to your configuration:

```sh
nix run github:cyprienruffino/reNix#deploy -- --host root@10.11.99.1 --config .
```

It copies the configuration to the tablet, which switches to it, getting
its packages from the binary caches.

Packages that aren't in a binary cache, such as your own apps, are built
for the tablet. Mark them `deploy` to have an x86_64 Linux PC cross-compile
them first, which is much faster than on the tablet:

```nix
remarkable.packages.myapp.deploy = true;
```

From other PCs (macOS, ARM Linux), the tablet builds them itself. An app
that CI builds into a binary cache needs neither: see
[The binary cache](#the-binary-cache).

The cross build is byte-identical to the tablet's native build, so the PC
publishes it as the output of the tablet's own derivation, signed with the
PC's key. The tablet trusts the PCs that deployed to it: keep that key
(`~/.config/renix/signing-key`) as safe as an SSH key. The PC's own Nix
isn't changed; `renix-deploy` uses a private store in
`~/.cache/renix/deploy`.

`renix-deploy --gc` collects garbage on the tablet and empties that store.

## Packaging an app

An app's `package.nix` is called with `callPackage`, and gets reNix's
builders as arguments: `mkAppLoadApp` (an AppLoad app with CMake, against
the tablet's Qt version), `mkXoviExtension` (a xovi extension from C++
sources), and `src`, the app's source. Other modules can declare packages
too, with `remarkable.packages.<name>`: a recipe, a source, and whether
others link against it. [reTerm](https://github.com/cyprienruffino/reTerm)'s
module is an example.

To develop an app (a dev shell with a cross compiler, an app template,
running an app on the PC, deploying and debugging it on the tablet), see
[reNix-devtools](https://github.com/cyprienruffino/reNix-devtools).

## Licence

MIT.
