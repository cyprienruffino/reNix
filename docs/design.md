# reNix: design

Nix and home-manager on the reMarkable Paper Pro family: everything a
user adds to the tablet, declared in one configuration, built
reproducibly, and rolled back as a whole.

## Goals

- **Everything a user adds is declared and managed by Nix**: AppLoad apps,
  xovi and its extensions, QML patches, command-line tools, and their
  settings. Nothing installed by hand, no other package manager.
- **Built from source**, reproducibly, with the sources pinned.
- **Nothing to compile on the tablet** in normal use: a binary cache, or
  a PC, provides the builds. The tablet can still build anything itself.
- **Survive reboots without help, and OS updates with one re-run of the
  installer.**
- **Touch reMarkable's own system as little as possible.**

Not goals:

- Managing the OS or xochitl. reNix lives in `/home`, beside reMarkable's
  software; the tablet isn't a NixOS machine.
- Package repositories and indexes, or a graphical manager.
- The reMarkable 1 and 2.

## The tablet's constraints

- **The root filesystem `/` is read-only.** `/etc` and `/var` are overlays
  on a tmpfs, reset at every reboot.
- **OS updates replace the root partition.** They write the other one of
  the A/B pair.
- **`/home` (~45 GB) is the only persistent, writable place.** Updates
  don't touch it; the user's documents live there too.
- **4 Cortex-A53 cores (Paper Pro) or 2 Cortex-A55 (Move), and 2 GB of
  RAM.** Kernel 6.12, with user and mount namespaces.
- **xochitl, the reMarkable interface, loads xovi through `LD_PRELOAD`.**
  `~/xovi/start` sets that up in a tmpfs drop-in and restarts xochitl, by
  hand after each reboot: an extension broken by an update can't cause a
  boot loop.
- **No systemd user manager runs.** home-manager's user services and timers
  never start.

## On the tablet

- **The store** lives in `/home/root/nix`, bind-mounted on `/nix` by a
  systemd mount unit. The mountpoint and the unit are the only changes to
  the root partition; the installer creates them by remounting `/`
  read-write, and puts them back after an OS update.
- **Nix runs single-user, as root, with no daemon.** The installer
  bootstraps it from the official release tarball; from the first switch on,
  home-manager manages it like any other package (`nix.package`, installed
  with `home.packages`), and updating reNix updates it.
  [nix.json](../nix.json) pins the version and the store path of the
  tarball's build, which cache.nixos.org has: `builtins.fetchClosure` takes
  it from there, since evaluating Nix's own flake takes minutes on a tablet.
  That takes the `fetch-closure` experimental feature, which the tablets'
  `nix.conf`, the installer and `renix-deploy` turn on.
- **Long jobs hold a wake lock.** The tablets suspend whenever no process
  holds one (the kernel's autosleep; xochitl holds one while the tablet is
  in use), even over SSH, in the middle of a job, until a packet wakes them:
  a switch that evaluates in about 20 s on a Paper Pro Move took 10 to 40
  minutes. `renix-deploy` holds one for a whole deploy (copying included)
  and another for the switch on the tablet; its garbage collection and the
  installer hold one too, each with a timeout should they die.
- **home-manager manages everything else.** `HOME` is `/home/root`, and all
  reNix places lives under it: `~/xovi/extensions.d`,
  `~/xovi/exthome/appload/<app>`, `~/.config/...`. Generations give
  rollback.

## Repositories

- **reNix** (this repo) holds what makes Nix work on a reMarkable: the
  installer, the home-manager modules, the builders, the catalogue of
  third-party software, `renix-deploy`, and the CI workflow app repos reuse.
- **An app's repo** holds its source and a `package.nix` for reNix
  (optional for a plain CMake app). Its CI builds it into the binary cache.
- **A user's config** is a flake with `homeConfigurations."root@<hostname>"`:
  reNix, home-manager and its apps' repos as inputs, and modules like any
  home-manager config (`home/` for what every tablet shares,
  `hosts/<tablet>/` for each one's own). `nix flake init -t
  github:cyprienruffino/reNix` creates one.

### Layout

```
reNix/
├─ flake.nix          wires the outputs from the folders below
├─ installer/         install.sh, uninstall.sh
├─ lib/               mkAppLoadApp, mkXoviExtension, mkXochitlLibrary,
│                     the cross toolchain (cross.nix), importDir,
│                     the VELBUILD importer (vellum/)
├─ modules/
│  ├─ base/           nix.conf, generations, files placed by other means
│  ├─ nix-mount/      checks /nix, warns after an OS update
│  ├─ packages/       remarkable.packages: what reNix builds
│  ├─ appload/        remarkable.appload.apps.<app>
│  ├─ xovi/           remarkable.xovi: xovi, extensions, scripts, tripletap
│  ├─ rmfakecloud/    remarkable.rmfakecloud: the rmfakecloud installer app
│  ├─ locale-settings/ remarkable.localeSettings: the time zone and keyboard app
│  ├─ sync-anything/  remarkable.syncAnything: files synced through the cloud
│  └─ vellum/         remarkable.vellum.packages: Vellum's packages
├─ catalogue/         third-party software, built from its upstream sources
├─ vellum/            index.json, Vellum's recipes as data (import.sh),
│  ├─ fixes.nix       what single packages need from reNix, and why
│  ├─ toolchains/     the build environments of the packages that compile
│  └─ recipes/        reNix's own recipes, for Vellum packages that can't
│                     build from their VELBUILD
├─ deploy/            renix-deploy
├─ ci/                what CI builds for an app repo
├─ templates/tablet/  the user-config skeleton
└─ docs/
```

## Packages

| Kind | Examples | Built against |
| --- | --- | --- |
| Standalone programs | CLI tools, reTerm, app backends | Nix's libraries |
| AppLoad apps | Dice, reChords | QML and `resources.rcc` run in xochitl's Qt; the backend is standalone |
| Code loaded into xochitl | xovi, AppLoad, extensions | the tablet's own libraries |

Code loaded into xochitl's process (`mkXochitlLibrary`, and
`mkXoviExtension` on top of it) must fit that process:

- built with a toolchain whose glibc is older than the tablet's (2.43);
- compiled against Qt headers of the tablet's version (6.10, from a second
  nixpkgs pinned for it), its Qt symbols left for xochitl to resolve;
- linked against libraries by name only: no store path in its RPATH, and
  no Nix fixup.

Each such library is checked after its build: no store path in its RPATH,
no glibc symbol newer than the tablet's.

`rcc` also comes from the Qt 6.10 nixpkgs, so `resources.rcc` files suit
the tablet's Qt.

### The registry

Every package reNix builds is declared to `remarkable.packages.<name>`: a
recipe (a `package.nix` for `callPackage`), a source, whether others link
against it (`library`), and whether a PC builds it (`deploy`). The AppLoad
and xovi modules declare theirs there, and so can any module (reTerm's
does). The recipe gets reNix's builders and the source as arguments.

### The catalogue

What reNix itself is built on: xovi and its scripts, AppLoad and its
shims, and qt-resource-rebuilder (which QML patches, and the hashtab
checks after an OS update, rely on). Each is built from its upstream
source at a pinned release, and CI caches them. A config uses them by
name (`remarkable.xovi.extensions.appload = { }`), at the same recipe path
CI builds, so the derivations match and the cache applies. Checks made
when packaging them: each extension's exported symbols match its upstream
release's, and the scripts are identical to upstream's files.

The catalogue is kept to that. Everything else that Vellum packages comes
from Vellum's own recipes (next section): reNix doesn't take over
maintaining packages that have maintainers.

Three exceptions, reNix's own:
[rmfakecloud-installer](https://github.com/cyprienruffino/rmfakecloud-installer),
an AppLoad app (`remarkable.rmfakecloud`) with rmfakecloud-proxy,
[locale-settings](https://github.com/cyprienruffino/locale-settings)
(`remarkable.localeSettings`), and
[remarkable-sync-anything](https://github.com/cyprienruffino/remarkable-sync-anything)
(`remarkable.syncAnything`), a xovi extension and an AppLoad app, each
built from its repo at a pinned commit.
Syncing with rmfakecloud needs three changes outside `/home`: the proxy's
service, `/etc/hosts` entries and a trusted CA. Upstream's installer, and
Vellum's package of it, make them by unmounting `/etc` (`umount -R /etc`),
which also unmounts what's mounted inside it: dropbear's host keys and
xovi's drop-in. A switch never writes the root filesystem, so the app makes
the changes instead, when tapped, through a bind mount of `/` as the
installer does (and through the overlay, to apply them at once). It also
sets each cloud's sign-in (xochitl.conf's tokens, `user-auth/`) and sync
state (the documents' `.tree`) aside while the other is in use: a cloud
then never syncs against the other's tree, where everything it lacks would
look deleted. The app's backend hands switching to `systemd-run`, since it
restarts xochitl, which closes the app.

locale-settings sets the time zone, `/etc/localtime`, the same way: on the
root filesystem through a bind mount of `/`, when tapped, and in the
overlay with `timedatectl`. Its keyboard layout is xochitl's `InputLocale`
setting, in `/home`.

### Vellum packages

A VELBUILD is an APKBUILD (Alpine's recipe format) plus hook functions
(`postinstall`, `postosupgrade`...); its `package()` mostly downloads
upstream's files and copies them under `/home/root`.

- `vellum/import.sh` reads every VELBUILD of a Vellum checkout into
  `vellum/index.json` (versions, dependencies, hooks, sources with their
  SHA-512), so evaluation never parses shell. It's regenerated whenever
  the `vellum` input is updated; `lib/vellum` checks the two match.
- `lib/vellum` makes each VELBUILD a derivation that fetches its sources by
  their checksums and runs its own `unpack()`, then `package()` and each
  subpackage's in order, each into an output of its own mirroring
  `/home/root`: as in abuild, `$pkgdir` stays the main package's, so a
  subpackage can take files from it (`foo-doc`'s man pages).
  It gives them abuild's environment: `$startdir` (the recipe's folder),
  `$srcdir`, `$SRCDEST`, `$builddir` (where it runs), abuild's messages
  (`msg`, `die`...), subpackage functions named as abuild names them
  (`foo-doc` runs `doc`), and the busybox tools recipes call (`unzip`). A
  package's systemd units (`systemdunits`) go in its output too.
- `modules/vellum` links the selected packages' files into `/home/root` and
  runs their hooks as Vellum does (install, upgrade, removal, from the
  previous generation's paths), with the tablet's tools first on PATH.
  Their files in `~/.vellum` are links into the store, so a hook's copy of
  them into the system (`cp -a`) copies the file (`cp -aL`): a link would
  break once its generation is collected. Dependencies come along.
- Nothing is installed twice. Vellum's packages of what the catalogue
  provides (xovi, xovi-extensions for xovi's scripts, AppLoad,
  qt-resource-rebuilder) are refused by name: a package that depends on
  one gets the catalogue's, and a switch asks for it to be enabled. A file
  placed both by a Vellum package and by the rest of the configuration
  fails the build, and so do conflicting packages (`!name`).
- Units go to `~/.local/share/renix/boot-units`, which the installer puts
  on the root filesystem, as Vellum's hooks would: a switch never writes
  there, and warns when a unit is missing or stale, or left behind by a
  removed package. It also warns when the OS is outside a package's
  range (`remarkable-os>=3.29`...).
- Not supported yet: other files outside `/home/root`.

#### Packages that compile

Vellum's `build()` runs in a container image (vbuild): reMarkable's SDK
(eeems/remarkable-toolchain) or toltec's images (Rust, Go, Python). reNix
rebuilds those images' environments with
Nix, in `vellum/toolchains/`:

- **The SDKs** (`vellum/toolchains/codex-sdk.nix`) are reMarkable's public
  installers, fetched by their checksums and run in a derivation (their
  post-relocation scripts get their interpreters' paths first). They're the
  same SDKs as the images', for the build machine's system (x86_64 or
  aarch64). Each is installed for `/opt/codex/<device>/<version>`, where
  the images have it (bubblewrap shows the output there while it
  installs): its scripts and the paths compiled into the packages (Qt's
  header names, in its asserts) are the image's, not a store path.
- **toltec's images** (`vellum/toolchains/toltec.nix`) are made from
  nixpkgs instead: toltec builds its own GCC and its base image's libraries
  for an old glibc, so that binaries also run on the reMarkable 1 and 2;
  here nixpkgs' aarch64 compiler builds them against nixpkgs' libraries,
  and they run on Nix's glibc from the store, like any nixpkgs program on
  the tablet. What recipes rely on is kept: `/opt/x-tools/switch-aarch64.sh`
  sets toltec's variables (`CROSS_COMPILE`, `CHOST`, `SYSROOT`,
  `PKG_CONFIG_LIBDIR`...), the compiler has toltec's names
  (`aarch64-remarkable-linux-gnu-gcc`...), Go is nixpkgs'
  (`GOTOOLCHAIN=local`), and so is Rust, stable in place of toltec's
  nightly (no recipe needs it), with crates' C compiled as toltec's older
  GCC takes it (`-std=gnu17 -fpermissive`). Recipes that install their
  build tools with `apt-get` get a stand-in that installs nothing and
  fails, but for the packages the image already has: Qt's `rcc`
  (qt6-base-dev), the tablet's Qt version, where Debian has it. Apps'
  manifests preload qtfb shims built against nixpkgs' libraries, as the
  apps are: Nix's loader doesn't search the tablet's, which `~/shims`'
  are built for. The packages may refer to the libraries, not to the
  compiler or headers.
- **The image's layout**: `build()` runs under bubblewrap in a fresh root,
  as in the container: `/home/root` and `/root` writable but not kept,
  `/bin/sh`, `/bin/bash`, `/usr/bin/env`, and the image's SDKs at
  `/opt/codex/<device>/<version>`: the three arm64 tablets' side by side
  in eeems/remarkable-toolchain's `-aarch64` ones, the Paper Pro's in its
  `-rmpp` one
  (`build()` sources the one it wants). Stripping uses the environment
  `build()` leaves, as vbuild does; the build tools Nix's environment sets
  for the build machine (`CC`, `STRIP`...) are unset first, as the image
  has none.
  It needs unprivileged user
  namespaces, which Ubuntu restricts by default
  (`kernel.apparmor_restrict_unprivileged_userns=0` lifts it; CI does).
- **What builds download** (crates, Go modules, git checkouts...) is fetched
  beforehand in a fixed-output derivation, pinned by its hash in
  `vellum/fixes.nix`, then put where the build looks for it; the build
  itself has no network.
- **One derivation per VELBUILD**: it runs `build()`, strips as vbuild
  does, then each package's and subpackage's `package()` into an output of
  its own. The 5 GB build tree isn't kept, and the outputs may not refer
  to the SDK or the downloads.
- **Built by CI**, on arm64 runners (ci/package.nix lists them), and cached:
  the SDK's 3.5 GB never reach the cache or the tablets. Building them, the
  SDKs and the downloads requires the `renix-toolchains` system feature,
  which only CI declares (`extra-system-features`), and each build first
  depends on a gate derivation that requires it and has nothing to fetch:
  a tablet that misses the cache stops at once instead of downloading SDKs
  or compilers to build them.

So far: tun (the TUN kernel module for each arm64 tablet), and the xovi
extensions built with the SDK alone (fix-ebook-links, fix-ligature-text,
ebook-fit-to-height, highlight-reflow); on toltec's images, keyd,
netevent, zerotier-one, pitwall (whose Go modules are pinned as a vendor
folder), and the Rust ones, whose crates are too: bandwhich,
chessmarkable, doomarkable, and fourcolour, retaskable and
saver-remarkable (with `rcc`); and puzzles, on toltec's Python image, whose
Python has okp, the one package a recipe pip-installs (pip finds it there).
The Paper Pro's 5.6.75 SDK, which reMarkable only published for x86_64
hosts, is replaced by 5.8.203's, the oldest for arm64 ones, for remarkdown,
tilem, vnsee-qtfb and yaft (the same files, the same sizes). What their
recipes download (git checkouts in `prepare()`, which doesn't run, Go
modules, the archives CMake fetches) is fetched beforehand by its pinned
hash, and what they install with `apt-get` (Go, xxd) is nixpkgs'. Oxide
isn't supported: it replaces reMarkable's interface, and its launcherctl
conflicts with tripletap (qtfblight, which needs its display server, goes
with it). A package whose image isn't in `vellum/toolchains/` is left out,
and so are recipes that install tools or download during `build()` in ways
reNix doesn't provide, unless reNix has its own recipe.

reNix's own recipes (`vellum/recipes/`) stand in for such packages, under
Vellum's name: netsurf (nixpkgs' image libraries, and NetSurf's libraries
from nixpkgs' recipes at the commits the fork pins: with nixpkgs' releases
it builds but crashes) and trmnl-remarkable
(nixpkgs' Go, the tablet's Qt rcc). Each installs the files of Vellum's
package, with the same metadata, so modules/vellum treats it as any other.
They are exceptions, kept to the packages worth it: reNix maintains them,
and a switch says so. CI builds and caches them as it does the compiled
packages.

`vellum/fixes.nix` lists every package reNix needs to do something for, by
name, each with why (and where upstream tracks it): its pinned downloads,
a step after its `package()` (puzzles' manifest gives it a font that OS
3.28 removed), dependencies that no longer hold, an own recipe. A switch
says so for the packages it installs whose files differ from Vellum's;
`nix eval github:cyprienruffino/reNix#vellumFixes` lists them all.
Changes to a whole image stay in the image.

### No builds during evaluation

A recipe must evaluate without building anything (no import from
derivation). A PC evaluates the tablet's config; a source fetched by an
aarch64 derivation can't be built there. Files a recipe reads at
evaluation time, such as a `Cargo.lock` or a `build.zig.zon.nix`, are
copied next to the recipe and refreshed when its source is bumped.

## Builds

A package reaches the tablet in one of three ways, by preference:

1. **The binary cache**, [renix.cachix.org](https://renix.cachix.org),
   which every tablet's `nix.conf` lists. CI fills it on GitHub's arm64
   runners: reNix's workflow builds the catalogue and the Vellum packages
   that compile, and each app repo's workflow (reNix's reusable
   [package.yml](../.github/workflows/package.yml)) builds its app exactly
   as a config does. A config gets these builds when
   its nixpkgs follows reNix's and its lock has the repos' latest commits.
2. **A PC, with `renix-deploy`**, for what no CI builds (an app being
   worked on): it cross-compiles and publishes the result as the tablet's
   own build. Below.
3. **The tablet itself**, natively, as a fallback.

The user's config itself is never cached: it's theirs, and small.

### Deploying from a PC: content-addressed derivations

A cross build normally has different store paths from the native build,
so the tablet would rebuild it. Instead:

- **Packages marked `deploy` are content-addressed**: a path is the hash of
  its content, not of its recipe.
- **The PC cross-compiles with a toolchain wired so the result is
  byte-identical to the native build** (`lib/cross.nix`): native aarch64
  glibc, gcc runtime and libraries from cache.nixos.org, the PC's own build
  tools, and the native build's name.
- **The PC publishes it** under the native derivation's content-addressed
  path, with a build trace entry, "the output of this derivation is that
  path", signed by the PC's key. Libraries first, then what links against
  them.
- **The tablet switches as always**, finds the entry, checks the
  signature, and downloads instead of compiling. Without the PC it compiles
  to the same path.

Requirements:

- `ca-derivations` is enabled on the tablets only. **The PC's own Nix is
  never changed**: `renix-deploy` runs the tablets' Nix version, pinned,
  against a private store (`~/.cache/renix/deploy`) where it's enabled.
  Nix versions differ in how they hash self-referencing outputs and lay out
  build traces, so the version has to match anyway.
- Nix's own code does everything it has a command for. The one thing
  written by hand is the signed build trace entry, which Nix has no command
  to add.
- The tablet trusts a PC's key once that PC has deployed to it: anyone
  holding the key can give the tablet builds.
- The cross build needs an x86_64 Linux PC: `lib/cross.nix` is wired for
  it, and building in a private store relies on Linux's namespaces. From
  any other PC (macOS, ARM Linux), and whenever the config has nothing for
  the PC to build, `renix-deploy` only copies the config with the PC's own
  Nix, and the tablet builds what it must itself.

## Files

- **Files placed by other means are moved aside, never deleted.** When a
  config manages a path that holds a file home-manager didn't link (put
  there by hand, or by another package manager), the switch moves it to
  `~/.local/state/renix/replaced/` instead of refusing to switch. AppLoad
  app folders are handled the same way. A rollback doesn't put them back.
- **Settings are files the config writes**, read-only on the tablet. An
  app that saves its own settings (literm's font size, from its menu) can't
  change them any more; the config does.
- **App data is never touched**: `~/.local/share/<app>` and the like are
  the apps' own.

## Garbage collection

- **A switch keeps the last 3 generations** (`remarkable.keepGenerations`)
  and deletes older ones: a count, not an age, since tablets are switched
  irregularly.
- **Nix collects by itself when space runs low**: `min-free` and `max-free`
  (3 and 6 GiB) in `nix.conf`. There's no timer, since no systemd user
  manager runs; and the margin is generous, since `/home` also holds the
  user's documents.
- **`renix-deploy --gc`** collects now: on the tablet, in the background
  (deleting many files is slow on its storage), and in the PC's private
  store.

## After a reboot, after an OS update

- **After a reboot:** the mount unit mounts `/nix`; everything else is in
  `/home`. xovi is started by hand (`~/xovi/start`) or by tripletap.
- **After an OS update:** `/nix`, its unit and Vellum packages' units
  (tripletap's...) are gone.
  Re-running the installer over SSH restores them; it's idempotent and finds
  the store in place. The rmfakecloud installer app's changes are gone
  too: tapping Set up in it restores them. So is locale-settings' time
  zone, which the app offers to set again. A switch flags what an update makes stale and
  doesn't fix by itself, since that restarts xochitl: qt-resource-rebuilder's
  hashtab, and QML patches written for another OS version.

## Measurements

Feasibility, on a Paper Pro Move (OS 3.29.1, 2026-12-19):

| Check | Result |
| --- | --- |
| Install | The tarball installs single-user as root once `nix.conf` has `build-users-group =` (no `nixbld` users). |
| Evaluation | `hello`: 1.5 s, 128 MB peak. `qt6.qtbase`: 10 s, 237 MB. First home-manager switch: 293 s, 644 MB (downloads included). Later switches: 14 s, 394 MB. |
| Symlinks | AppLoad runs an app whose folder is a symlink into the store; xovi loads an extension `.so` symlinked into the store. |
| Nix-linked backend | reChords, built against Nix's glibc, runs under xochitl and xovi's preload. |

A first `renix-deploy --gc`, after two days of setup that included builds
on the tablet, freed 4.7 GiB in about 10 minutes.

## Known limitations

- The Qt 6.10 nixpkgs follows the tablet's current OS, as Vellum's QML
  patches do: an OS update that changes its Qt version needs it updated,
  and one that changes the QML a patch changes needs Vellum's update.
- Only x86_64 Linux PCs cross-compile for the tablet. An aarch64 PC (Apple
  silicon, through a Linux builder) could build the native derivation
  directly, without the cross toolchain; `renix-deploy` doesn't yet.
- ghostty-vt (Zig), and so reTerm, doesn't build byte-identically between
  native and cross, or between two machines: a tablet that builds it itself
  gets its own path.
