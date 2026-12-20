# reNix: design

Nix and home-manager on the reMarkable Paper Pro family. Install, remove
and roll back apps, xovi extensions and tools from the tablet itself, from
reTerm, with no PC needed after the first setup.

Status: Phase 0 (feasibility) and Phase 1 (the installer) are done; Phase 2 (modules and our apps) is next.

## Goals

- Manage the tablet's software declaratively: AppLoad apps, xovi and its
  extensions, reTerm, command-line tools. That covers installing, upgrading,
  removing and rolling back.
- Work entirely on the tablet once bootstrapped, toolchain included. A PC
  is optional, to build faster and push.
- Survive reboots without help, and OS updates with one re-run of the
  installer.
- Reuse Vellum's packages without hand-porting or re-maintaining them.
- Touch reMarkable's own system as little as possible.

Not goals, for now:

- Package repositories and indexes.
- A graphical manager.
- The rM1 and rM2.

## The tablet's constraints

- **The root filesystem `/` is read-only.** `/etc` and `/var` are overlays on
  a tmpfs, reset at every reboot.
- **OS updates replace the root partition.** They write the other one of the
  A/B pair.
- **`/home` (~45 GB) is the only persistent, writable place.** Updates don't
  touch it.
- **The hardware is 4 Cortex-A53 cores and 2 GB of RAM.** Kernel 6.12, with
  user and mount namespaces.
- **xochitl, the reMarkable interface, loads xovi through `LD_PRELOAD`.**
  `~/xovi/start` sets that up in a tmpfs drop-in and restarts xochitl, by
  hand after each reboot. That's deliberate: an extension broken by an
  update can't cause a boot loop.

## Architecture

### On the tablet

- **The store** lives in `/home/root/nix`, bind-mounted on `/nix`.
  - The mountpoint `/nix` is the only change to the root partition. It's
    created by remounting `/` read-write, the technique Vellum's
    `mount-rw` uses.
  - A systemd mount unit in the real `/etc`, under the overlay, mounts it
    at boot.
  - An OS update loses both. Re-running the installer restores them.
- **Nix runs single-user, as root, with no daemon.** It comes from the
  official release tarball for aarch64-linux, which brings its own glibc and
  CA certificates.
- **home-manager manages the configuration.** `HOME` is `/home/root`, and
  everything we place lives under it: `~/xovi/extensions.d`,
  `~/xovi/exthome/appload/<id>`, `~/.config/...`.
  - Generations give rollback.
  - Activation scripts run the packages' hooks.

### Two kinds of repo

- **reNix** (this repo, shared) holds what makes Nix work on a reMarkable:
  - the installer;
  - the home-manager modules;
  - the library functions, the Vellum compatibility layer included;
  - our own packages;
  - a template for user configs.
- **A user's config** holds what they install and how it's configured: a
  flake with `homeConfigurations."root@<tablet>"`, and reNix, home-manager
  and nixpkgs as inputs. It's split into folders like any home-manager
  config: `home/` for what every tablet shares, `hosts/<tablet>/` for each
  tablet's own.
  - It can be a git repo, or a plain folder on the tablet. That's the
    user's choice.
  - `nix flake init -t github:cyprienruffino/reNix` creates the skeleton.

### reNix's layout

```
reNix/
├─ flake.nix              thin: wires outputs from the folders below
├─ installer/             install.sh, uninstall.sh (the only non-Nix code)
├─ lib/
│  ├─ import-dir.nix
│  ├─ appload-app.nix     mkAppLoadApp
│  ├─ xochitl-library.nix mkXochitlLibrary: what loads into xochitl
│  └─ xovi-extension.nix  mkXoviExtension
├─ modules/               home-manager modules, one folder each
│  ├─ nix-mount/          checks /nix, warns after an OS update
│  ├─ xovi/               xovi and extensions.d
│  ├─ appload/            remarkable.appload.apps.<id>
│  └─ packages/           remarkable.packages: what reNix builds
├─ catalogue/             xovi, AppLoad, extensions, patches, tripletap, from source
├─ templates/tablet/      the user-config skeleton
└─ docs/
```

Every folder is a `default.nix` gathering its siblings. No file does
everything.

### Kinds of package

| Kind | Examples | Built against |
| --- | --- | --- |
| Standalone programs | CLI tools, reTerm, app backends | Nix's libraries, normally |
| AppLoad QML apps | Dice, reChords | QML and `resources.rcc` run in xochitl's Qt; the backend is standalone |
| Code loaded into xochitl | xovi, AppLoad, xochitl-helpers | the tablet's glibc (its dynamic linker), Qt headers of the tablet's version (6.10) |

The third kind doesn't use Nix's libraries.
`mkXoviExtension` links against the tablet's dynamic linker and leaves Qt
symbols for xochitl to resolve. It uses a nixpkgs pinned to Qt 6.10 for
the headers, separate from the main nixpkgs. That's the approach of
cyps-remarkable-tools' rm-sdk build today.

### Builds

- **Everything is a native aarch64-linux derivation.** The PC builds under
  QEMU (`boot.binfmt.emulatedSystems`), the tablet natively. Store paths
  are identical, so builds from either place mix freely.
- **The toolchain on the tablet** is nixpkgs' native GCC, CMake, Ninja and
  Qt tools, from cache.nixos.org.
- **On the tablet:** `home-manager switch --flake <config>#root@<tablet>`.
- **From the PC:** a `deploy` helper builds the same configuration, runs
  `nix copy --to ssh://root@<tablet>`, and activates it over SSH.

### Fast builds from the PC: content-addressed derivations (planned)

QEMU is slow for big packages (Verovio: about 2 hours on the laptop), and
an ordinary cross build has different store paths from the native one, so
the tablet would rebuild it. The chosen way out, proven on reChords and
reScoreable (`experiments/ca`):

- **Our heavy packages are content-addressed** (`__contentAddressed`): a
  path is the hash of its content, not of its recipe.
- **The PC cross-compiles at full speed**, with a toolchain wired so the
  result is byte-identical to the native build: native aarch64 glibc, gcc
  runtime and libraries (from cache.nixos.org), the PC's own build tools
  (moc, rcc), and the native build's name.
- **The PC publishes** the result under the native derivation's
  content-addressed path, with a realisation saying "the native derivation's
  output is this path", signed by the PC's key.
- **The tablet builds natively, as always**, but finds the realisation in
  the PC's cache (or the pushed store), checks the signature, and downloads
  instead of compiling. Without the PC it compiles, to the same path.

What it needs:
- `ca-derivations` enabled on the tablets (reNix's base module). **Not on
  the PC's own Nix**: the PC's tooling runs the tablets' Nix version, pinned,
  against a private store where it's enabled. 2.34 and 2.36 hash
  self-referencing outputs differently and lay out caches differently, so
  the version has to match anyway.
- Nix's own code for everything it has a command for: the CA path (a CA
  copy of the cross build), the resolved derivation, the cache. The one
  thing written by hand is the signed realisation, which Nix has no command
  to add; a fresh store on the same Nix checks it on every publish.
- A check that the cross build really is identical, per package: the
  tablet's own build (or `nix build --rebuild`) must give the same path, and
  the PC can run that check under QEMU once, before trusting a package's
  cross build.
- A signing key on the PC, trusted by the tablets (`trusted-public-keys`).

The other routes stay open: native aarch64 CI builders feeding a binary
cache (no claim to trust, but needs CI), and importing a cross build under
the native input-addressed path (a claim nobody can check without
rebuilding).

### Vellum packages

*Superseded on 2026-12-20: reNix's catalogue builds the same packages
from their upstream sources (Vellum's recipes mostly repackage upstream's
release binaries), and Vellum was removed from the tablets. The importer
below was removed from reNix; it's in the history (lib/vellum).*

- A VELBUILD is an APKBUILD plus hook functions (`postinstall`,
  `predeinstall`, `postosupgrade`...). Their `package()` mostly downloads
  upstream releases and copies them under `/home/root`.
- `lib/vellum` runs `package()` in a derivation, with `$pkgdir` set to the
  output.
- It turns the hooks into home-manager activation steps.
- It shims Vellum's helpers (`mount-rw`, `mount-restore`).
- Prebuilt binaries skip Nix's fixup: no patchelf, no stripping.
- vellum-dev/vellum is a flake input: updating every imported package is
  one input bump.
- Packages whose hooks do something unusual get hand-written overrides.
- Vellum's recipes are MIT-licensed; reNix credits them.

### After a reboot, after an OS update

- **After a reboot:** the mount unit mounts `/nix`. Everything else is in
  `/home`. xovi is still started by hand (`~/xovi/start`), or by tripletap
  once that's a module.
- **After an OS update:** `/nix` and its unit are gone. Re-run the installer
  over SSH. It's idempotent and finds the store already there. reTerm needs
  xovi, so this step can't run from it.

## Phases

### Phase 0: feasibility (by hand, on the Move)

1. Create `/nix` and bind-mount `/home/root/nix` onto it. Install the 2.36.1
   tarball single-user. Run `nix run nixpkgs#hello` from the cache.
2. Measure the time and peak RAM of evaluating nixpkgs, and of a minimal
   home-manager switch.
3. Check that AppLoad accepts a symlinked app folder, and xovi a symlinked
   `.so`. If not, the modules copy the files.
4. Check that a backend with Nix dependencies works when AppLoad starts it
   from xochitl, which passes on xovi's `LD_PRELOAD`.
5. Test `nix copy` from the PC, with a build under QEMU.

Results on the Move (OS 3.29.1, 2026-12-19). All five checks pass:

| Check | Result |
| --- | --- |
| 1. Install | The tarball installs single-user as root once `~/.config/nix/nix.conf` has `build-users-group =` (no `nixbld` users). `nix run nixpkgs#hello` works from the cache. |
| 2. Evaluation | `hello`: 1.5 s, 128 MB peak. `qt6.qtbase`: 10 s, 237 MB. First home-manager switch: 293 s, 644 MB (downloads included). Later switches: 14 s, 394 MB. |
| 3. Symlinks | AppLoad lists and runs an app whose folder is a symlink into the store. xovi loads an extension `.so` symlinked into the store. home-manager's links work. |
| 4. Nix-linked backend | reChords, built natively on the tablet against Nix's glibc 2.42 (tests included, 175 s), runs under xochitl and xovi's preload: its backend reads the pen and recognises notes. |
| 5. `nix copy` from the PC | Built under QEMU on the laptop (137 s), then `nix copy --to "ssh://root@<tablet>?remote-program=/home/root/.nix-profile/bin/nix-store"` sent only the missing path (2 s). The tablet, building the same flake, found it already there: same store path, nothing compiled (6 s). |

Found along the way:

- **No systemd user manager** runs on the tablet. Modules must not rely on
  home-manager's user services.
- **Qt versions differ.** nixpkgs 26.05 has Qt 6.12; the tablet has 6.10.
  `rcc` output must suit 6.10: Phase 0 forced zlib compression. In-process
  code needs the pinned Qt 6.10 headers.
- **The store** took 2.7 GB after these tests.

### Phase 1: the installer

- It creates `/nix` and the boot unit.
- It installs Nix and writes `nix.conf` (flakes, single-user).
- It bootstraps home-manager with a starter config.
- It can be re-run safely, and has an uninstall path.

### Phase 2: modules and our apps

- `mkAppLoadApp` and the `appload` module, with Dice first: install, open,
  remove, roll back. Its data in `~/.local/share` is never touched.
- Then reChords, reScoreable and reCrossable.
- Then reTerm, with `programs.reterm.settings`.
- Then rm-sdk, moved here from cyps-remarkable-tools.

Decisions so far:

- **Our apps are packaged in reNix's `packages/`.** Each app's source is a
  flake input (`flake = false`), so the app repos stay untouched and don't
  depend on reNix before it's published. Per-app flakes using
  `reNix.lib.mkAppLoadApp` can come later.
- **Superseded (2026-12-20): no app sources in reNix.** The user's config
  has the app repos as its flake inputs and gives them to home-manager
  (`remarkable.appload.apps.<id>.src`). Each app's repo has its own
  `package.nix` (reNix falls back to a plain `mkAppLoadApp`); rm-sdk (now xochitl-helpers) has its
  own repo; reTerm's flake has the module, which declares reTerm and its
  libraries. `renix-deploy` cross-compiles whatever a config declares in
  `remarkable.packages`.
- **`rcc` comes from `nixpkgs-qt`** (nixos-25.11, Qt 6.10.2), matching the
  tablet's Qt 6.10.3.
- **reScoreable's backend uses Qt.** It gets its own, from nixpkgs, instead
  of linking against the tablet's. reChords showed a Nix-linked backend runs
  fine under xochitl.
- **reTerm keeps its own flake** and its own nixpkgs pin, for zig and
  ghostty. Its `packages.aarch64-linux.reterm` is a native build, the same
  on the tablet and under QEMU.
- **Taking over hand-installed apps.** An app folder installed by hand is
  moved aside to `~/.local/state/renix/replaced/`, never deleted. A rollback
  past that point leaves the app uninstalled; it doesn't restore the
  hand-installed copy.

Tested on the Move:

- Dice installed through `remarkable.appload.apps.dice.enable`, built
  natively on the tablet in 2 min. It opens with its data intact.
- Rolling back one generation removes it; switching again brings it back.

### Phase 3: Vellum packages

- The importer first.
- Then qt-resource-rebuilder, AppLoad, xovi and extensions.
- The hand-installed xovi is migrated last: a broken xovi takes xochitl down
  with it.

### Phase 3.5: fast PC builds

- Content-addressed derivations for our heavy packages, cross-compiled on
  the PC and published as their native builds (see "Fast builds" above).
- `renix-deploy` cross-builds, publishes into the tablet's store, and
  switches; the tablet's own `home-manager switch` substitutes the same.

### Phase 4: daily use

- Switching from reTerm, and deploying from the PC.
- The user-config template.
- Docs.
- Later, a binary cache for our packages.

## Open questions

- The pinned Qt 6.10 nixpkgs for in-process code, and how to follow the
  tablet's Qt when an OS update changes it.
- Moving the rest of cyps-remarkable-tools' packaging here. That repo is a
  catch-all to be streamlined later.
