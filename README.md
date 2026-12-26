# reNix

Nix and [home-manager](https://github.com/nix-community/home-manager) for
the reMarkable Paper Pro and Paper Pro Move.

In early dev. Don't use it over [Vellum](https://github.com/vellum-dev/vellum)
and [ReManager](https://remanager.io/) unless you have a very good reason to do so.

Declare everything you add to your tablet in one configuration: AppLoad
apps, xovi and its extensions, QML patches, command-line tools, and their
settings. Switch to it from the tablet or from a PC, and roll back to an
earlier generation. reMarkable's own system is left alone: reNix lives in
`/home`, and survives reboots and OS updates. (The exceptions are two
apps, [rmfakecloud](#rmfakecloud) and [Locale settings](#locale-settings),
which change system files when you tap them.)

- **AppLoad apps**, built from their sources.
- **xovi and AppLoad**, built from their upstream sources.
- **Vellum's packages**: extensions, QML patches and tools, by name, from
  their [Vellum](https://vellum.delivery) recipes.
- **Anything from nixpkgs**: git, a compiler, Claude Code...
- **A binary cache**: what reNix builds comes ready-made, so the tablet
  doesn't compile.
- **Deploying from a PC**: an app you're working on is cross-compiled on
  the PC, and the tablet uses that build as its own.

How it works, and why: [docs/design.md](docs/design.md).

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
lists the earlier ones, to roll back to. Nix itself is one of the
configuration's packages: updating reNix (`nix flake update reNix`)
updates it, like everything else.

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

### xovi and extensions

```nix
remarkable.xovi = {
  enable = true;
  extensions = {
    appload = { };                  # built by reNix
    qt-resource-rebuilder = { };
    xochitl-helpers.src = inputs.xochitl-helpers;   # from its source
  };
  tripletap.enable = true;          # press the power button 3 times to start xovi
  tripletap.settings.TRIGGER_ACTION = "toggle";
  scripts.pre-start.my-hook = "${myHook}/bin/my-hook";   # run by ~/xovi/start
};
```

reNix builds xovi and its scripts, AppLoad and qt-resource-rebuilder (which
QML patches rely on) itself, from their upstream releases. Other extensions
and QML patches come from [Vellum](#vellum-packages).

xovi loads extensions when xochitl starts: after a switch that changes
them, run `~/xovi/start`. It restarts xochitl, closing what's open, so
reNix never runs it for you, and never starts xovi at boot: an extension
broken by an OS update can't lock you out. A switch also warns about what
needs doing by hand, such as rebuilding qt-resource-rebuilder's hashtab
after an OS update (`~/xovi/rebuild_hashtable`).

### Locale settings

The tablet's system runs on UTC, so a clock in the quick settings, or an SSH
session, shows the time in UTC. To set its time zone and keyboard layout:

```nix
remarkable.localeSettings.enable = true;
```

This installs the
[Locale settings](https://github.com/cyprienruffino/locale-settings) AppLoad
app. A switch changes nothing else. In the app, the time zone applies at
once: it's `/etc/localtime` on the root filesystem, which the app writes
when you tap. An OS update resets it, and the app then offers to set it
again. The keyboard layout is xochitl's, for keyboards plugged in or paired
and the Type Folio, among the nine layouts xochitl has.

Either can come from the configuration instead, and the app then can't
change it:

```nix
remarkable.localeSettings = {
  enable = true;
  timezone = "Europe/Paris";
  keyboardLayout = "fr_FR";   # en_US, en_UK, fr_FR, de_DE, it_IT, es_ES,
                              # no_DK, no_NO, no_SV, or auto
};
```

A switch sets the keyboard layout. It only warns while the time zone isn't
the configuration's, and the app sets it when you tap Set.

### Syncing files between tablets

To sync app data, or any file, between your tablets through reMarkable's
own cloud:

```nix
remarkable.syncAnything = {
  enable = true;
  paths = [ ".local/share/score/scores" ];   # relative to /home/root
};
```

This installs
[remarkable-sync-anything](https://github.com/cyprienruffino/remarkable-sync-anything):
a xovi extension that wraps each file in a PDF document xochitl syncs, and
hides those documents from the library, and an AppLoad app that shows
what's synced, conflicts and a trash. Declare the paths on each tablet
that should have them. It syncs while xovi runs; after the switch that
installs it, run `~/xovi/start`. Its README lists what not to sync, and its
caveats: the documents show in reMarkable's other apps, and an OS update
can stop it until it's updated.

### rmfakecloud

To sync with your own [rmfakecloud](https://github.com/ddvk/rmfakecloud)
server instead of reMarkable's cloud:

```nix
remarkable.rmfakecloud = {
  enable = true;
  url = "https://rmfakecloud.example.com";   # the server's STORAGE_URL
};
```

This installs the
[rmfakecloud installer](https://github.com/cyprienruffino/rmfakecloud-installer)
AppLoad app, with
[rmfakecloud-proxy](https://github.com/ddvk/rmfakecloud-proxy) and its
config. A switch changes nothing else. Tapping the app's switch button
sets up three things on the root filesystem, and restarts xochitl:

- the proxy, a service started at boot;
- `/etc/hosts` entries that send reMarkable's cloud addresses to it;
- a CA that signed the proxy's certificate, generated on the tablet and
  added to the trusted ones.

Then sign in from Settings, under Account, with a code from rmfakecloud's
web UI. On OS 3.29, rmfakecloud 0.0.34 and earlier can't serve an account
with no documents yet ("Invalid generation value '0'"): upload one through
its web UI first. The app switches back to reMarkable's cloud the same way, removing
the three. Each cloud's sign-in and sync state are set aside while you use
the other, so switching back doesn't need a new sign-in, and neither cloud
sees the other's changes as deletions. An OS update removes the three:
open the app and tap Set up again. `~/xovi/exthome/appload/rmfakecloud-installer/backend/rmfakecloud-installer`
does the same over SSH (`status`, `on`, `off`).

### Vellum packages

Everything packaged for [Vellum](https://vellum.delivery), reMarkable's
community package manager, installs by name, built from its own recipe
(its VELBUILD), which Vellum's maintainers keep up to date:

```nix
remarkable.vellum.packages = [ "rm-shot" "bluetooth-settings" "ghostbuster" ];
```

Their dependencies come along, and their hooks run as Vellum runs them.
After a switch that changes xovi's files, run `~/xovi/start`. reNix pins
Vellum's recipes: updating reNix updates them.

- **Nothing is installed twice.** Vellum's packages of what reNix builds
  itself (xovi, AppLoad, qt-resource-rebuilder) are refused, and a switch
  says what to enable when a package needs one. A file that a Vellum package
  and the rest of your configuration both place fails the switch, and so do
  packages that Vellum says conflict.
- **Boot units** (tripletap's...) are put on the root filesystem by the
  installer, not by a switch: re-run it when a switch says one is missing.
- **OS versions**: a switch warns when the OS is outside a package's range.
- **Packages that compile code** build in a Nix version of the environment
  Vellum builds them in, and reNix's CI caches them, so tablets download
  them: tun, the xovi extensions
  fix-ebook-links, fix-ligature-text, ebook-fit-to-height and
  highlight-reflow (with reMarkable's SDK), keyd, netevent, zerotier-one,
  pitwall, bandwhich, chessmarkable, doomarkable, fourcolour,
  retaskable, saver-remarkable and puzzles (with nixpkgs' compilers, Rust
  and Python, in place of toltec's: they run on Nix's libraries),
  remarkdown, tilem, vnsee-qtfb and yaft (with reMarkable's SDK). Other
  compiled packages aren't available yet, nor are packages with files
  outside `/home/root`.
- **A few packages come from reNix's own recipes**, because their Vellum
  recipe can't build in Nix (it installs tools or downloads during its
  build): netsurf and trmnl-remarkable. They install the same files, under
  the same names, and reNix keeps them up to date rather than Vellum: a
  switch warns when you use one.
- **Some packages need a fix to build or run**, such as a font that a
  newer OS removed (puzzles): reNix applies it, and a switch says so for
  those whose files then differ from Vellum's. `vellum/fixes.nix` has them
  all, each with why; `nix eval github:cyprienruffino/reNix#vellumFixes`
  lists them.

### Files that were already there

When your configuration manages a file that something else put there (by
hand, or another package manager), the switch moves the old one to
`~/.local/state/renix/replaced/` rather than refusing to switch. Nothing is
deleted.

Files your configuration writes are read-only on the tablet: an app that
saves its own settings can't change them any more; your configuration
does.

### Old generations

A switch keeps the last 3 generations (`remarkable.keepGenerations`). Nix
deletes what they no longer use by itself when free space drops below
3 GiB; `renix-deploy --gc` (below) does it right away.

## The binary cache

What reNix builds is cached on
[renix.cachix.org](https://renix.cachix.org), which every tablet's
`nix.conf` lists, so a switch downloads it rather than compiling. CI fills
it on arm64 runners: reNix's workflow builds xovi, AppLoad and the
compiled Vellum packages, and an app's repo can build its app with
reNix's reusable workflow, [package.yml](.github/workflows/package.yml).
Vellum packages that only copy files aren't cached: the tablet downloads
upstream's files and copies them itself.

For the cache to apply, your configuration's nixpkgs must follow reNix's
(`nixpkgs.follows = "reNix/nixpkgs"`, as in the template), and its lock
must have the latest commits: `nix flake update`.

## Deploying from a PC

Instead of switching on the tablet, you can keep your configuration on a
PC, Linux or macOS, and deploy it from there. The PC needs
[Nix](https://nixos.org/download/) with flakes enabled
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
