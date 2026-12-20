# reNix

Nix and [home-manager](https://github.com/nix-community/home-manager) on the
reMarkable Paper Pro and Paper Pro Move. Declare what your tablet runs (apps,
xovi extensions, tools), then install, remove and roll back from the tablet
itself, or build on a PC and push.

Status: early. The installer, AppLoad apps, xovi extensions and deploying from a PC work.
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
remarkable.appload.apps.rechords.src = inputs.rechords;  # its source
remarkable.appload.apps.myapp.package = myPackage;      # any app folder
```

An app's source is your config's: typically a flake input (`flake = false`
for a repo that isn't a flake), passed to your modules (`extraSpecialArgs`,
as the template does). reNix builds it with the source's `package.nix`, or
without one as a plain CMake app (`mkAppLoadApp { src; }`). A `package.nix`
is for `callPackage`, and gets reNix's builders as arguments:
`mkAppLoadApp`, which builds an AppLoad app with CMake against the tablet's
Qt version, and `src`, the source.

Each app is linked into `~/xovi/exthome/appload/<name>`. Tap Reload in
AppLoad's menu after a switch.

An app folder you installed by hand is moved aside to
`~/.local/state/renix/replaced/` the first time reNix installs one of the same
name. It's never deleted, since some apps keep their settings inside it, but
it isn't put back either if you later roll back past that switch. Apps' data
elsewhere (`~/.local/share/<app>`...) is never touched.

### xovi extensions

```nix
remarkable.xovi.extensions.xochitl-helpers.src = inputs.xochitl-helpers;  # its source
remarkable.xovi.extensions.other.package = myExt;                         # $out/other.so
```

reNix builds an extension with its source's `package.nix`, which gets
`mkXoviExtension` (see below).

Each extension is linked into `~/xovi/extensions.d/<name>.so`. xovi loads
extensions when xochitl starts, so after a switch that changes one, run
`~/xovi/start`. That restarts xochitl and closes what's open, which is why
reNix never does it for you. `reNix.lib`'s `mkXoviExtension` builds an
extension against the tablet's Qt version.

### Packages from other modules

Both kinds are declared to `remarkable.packages`, which builds them
content-addressed, and a module can declare its own there: a recipe, a
source, and whether others link against it (`library = true`). reTerm's
module, for instance, declares reTerm and the two libraries it links
against ([reTerm](https://github.com/cyprienruffino/reTerm)'s README has how
to add it).

xovi itself and AppLoad are still installed the usual way, by hand or with
Vellum. reNix only adds to them, for now.

### The binary cache

What reNix builds comes ready-made from reNix's binary cache,
[renix.cachix.org](https://renix.cachix.org), which every tablet's
`nix.conf` lists, with its key ([nix.json](nix.json)): a switch on the
tablet downloads it instead of compiling it. CI fills it, on GitHub's arm64
runners: each app repo's workflow builds the app exactly as a tablet's
config does (with [ci/package.nix](ci/package.nix), through reNix's
reusable workflow, [package.yml](.github/workflows/package.yml)), on every
push and daily.

A config gets the cached builds when it uses the same nixpkgs as reNix
(its `nixpkgs` follows `reNix/nixpkgs`) and locks reNix's and the apps'
latest commits: `nix flake update`.

### Deploying from a PC

For an app CI doesn't build, such as one you're working on, a PC can build
it instead of the tablet:

```nix
remarkable.packages.myapp.deploy = true;
```

```sh
nix run github:cyprienruffino/reNix#deploy -- --host root@10.11.99.1 --config .
```

`renix-deploy` cross-compiles the packages with `deploy` set
and pushes them to the tablet, which then
switches to the config, building only the small rest. `--name` picks the
config's `homeConfigurations` entry (default: `root@<the tablet's
hostname>`).

How the tablet can use a PC's build as its own: these packages are
content-addressed, so a package's path depends only on its contents. The
cross build is byte-identical to a native build, so the PC publishes it as
the output of the tablet's own derivation, with a build trace entry signed
by the PC's key (made on first use, in `~/.config/renix`). Libraries come
first, then what links against them. The tablet still fetches build inputs
(compilers, headers) from cache.nixos.org, but compiles none of them, and
without a PC it builds the same packages natively, to the same paths.

The tablet trusts the PCs that deploy to it: `renix-deploy` adds its key to
`~/.local/state/renix/nix.conf` on the tablet, with the folder of build
trace entries as a substituter, and the tablet's `nix.conf` includes that
file. Whoever holds a trusted PC's key (`~/.config/renix/signing-key`) can
give the tablet builds of their choosing, so keep it as safe as an SSH key;
to stop trusting a PC, remove its key from that file.

The PC's own Nix isn't touched: `renix-deploy` runs the tablets' Nix
version ([nix.json](nix.json)) against a store of its own, in
`~/.cache/renix/deploy`, with content-addressed derivations enabled there
only. [experiments/ca](experiments/ca) has how this was worked out.

### Your config

Your config is yours: a flake with reNix as an input, split into modules
like any home-manager configuration. It can be a plain folder on the tablet,
or a git repo you deploy from a PC.

## Licence

MIT.
