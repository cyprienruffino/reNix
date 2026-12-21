# Experiment: cross builds as content-addressed native builds

This is now how reNix deploys: [renix-deploy](../../deploy) grew out of it.
Its scripts (publish.sh, verify.sh, chain.nix and the test flakes) are in
git history, up to commit e19da6e; what follows records what was checked,
and how.

**Byte-identity, all packages (2026-12-20)**, with identical.nix on GitHub's
arm64 and x86_64 runners: 6 of 8 identical. ghostty-vt (built with Zig)
differs between the native and cross builds, and even between two x86_64
machines' cross builds; reTerm, which links it statically, then differs
too. The tablets use the PC's builds, so this only matters if a tablet
builds them itself: it then gets its own paths, which work the same.

The question: can a PC cross-compile a package at full speed, and have a
tablet use that result as if it had built the package natively, so the
tablet never compiles it but still could?

Answer, for reChords (2026-12-19) and reScoreable (2026-12-20): **yes**.

## What was done

1. **A cross build that's byte-identical to the native one**
   (`laptop-flake.nix`, the PC's). Cross-compiling as nixpkgs does by default differs
   from the native build in three ways, each fixed:
   - the cross glibc and gcc runtime are other store paths: link against the
     native aarch64 ones (from cache.nixos.org) instead, with the cross gcc's
     wrapper pointed at them;
   - the cross toolchain's own gcc runtime path is hardcoded in its wrapper's
     flags: rewritten to the native one;
   - nixpkgs names cross builds `<name>-aarch64-unknown-linux-gnu`, and the
     binary's link-time RPATH contains its own output path, so its length
     shifts every section after `.dynstr`: the name is set back with
     `lib.overrideDerivation` (nixpkgs has no opt-out).

   Then every file of reChords is identical, and so is its NAR, apart from
   the store path's hash. Its references are the native glibc and gcc runtime.
   The cross build took 52 s against 137 s under QEMU, on the PC.

2. **The same content-addressed path on both sides.** With
   `__contentAddressed = true`, a Paper Pro's native build of reChords and a
   CA copy of the PC's cross build both land at
   `/nix/store/4rvfq9q8...-rechords-...`.

3. **Publishing** (`publish.sh`), with Nix's own code wherever Nix has a
   command for it. Everything runs on the tablets' Nix version (2.36.1,
   pinned from its release) against a store of its own, with
   `ca-derivations` enabled there only: the PC's own Nix is never changed.
   - *The CA path*: `deploy/copy.nix`, a content-addressed derivation that copies
     the cross build under the native build's name, turning the cross
     build's own path into its output's. Nix hashes it as it would the native
     output, self-references included.
   - *The key*: Nix 2.36 keys build traces by the *resolved* derivation,
     each input derivation replaced by its output paths in `inputs.srcs`.
     `deploy/resolve.py` does that replacement on `nix derivation show -r`'s JSON
     (input-addressed inputs only), and `nix derivation add --dry-run` gives
     the path.
   - *The cache*: `nix copy --to file://...`, which writes the NARs and
     narinfos (`CA: fixed:r:sha256:...`, no signature needed).
   - *The build trace entry*, "the output of this resolved derivation is that
     path": `deploy/sign-trace.py`. Nix has no command to add an entry for a
     derivation it didn't build (`nix store build-trace` only reads and
     deletes; `nix store submit-output` works only inside a build), so it's
     written as `build-trace-v2/<resolved drv>/out.doi`,
     `{"outPath": ..., "signatures": ["<key>:<base64>"]}`, the signature
     ed25519 over `{"key":{"drvPath":...,"outputName":"out"},"value":{"outPath":...}}`
     (compact, keys sorted). That format is the part most likely to change
     with Nix versions, hence the check below.

4. **Nix checks it** (`verify.sh`): a fresh store, on the same Nix, that may
   not build anything and requires signatures, gets the native CA
   derivation from the cache. A wrong path, key or signature fails there: with
   the signature corrupted, Nix ignored the entry and tried to build.

5. **On the tablet** (`tablet-test.sh`, on a Paper Pro): delete the output and its
   build trace entry, then `nix build` the native CA derivation with the cache
   as a substituter and its key trusted. It downloaded reChords in 12 s
   instead of building it (66 s), recorded the signed entry, and
   `nix store verify` passed.

## Checked (2026-12-20)

All with Nix 2.36.1's own results, against a Paper Pro's where it has one:

| | CA path | Resolved derivation | Fresh-store check |
|---|---|---|---|
| reChords | `4rvfq9q8`, as the tablet's native build | `xjwxv9js`, as the tablet's | passes; fails with a bad signature |
| reScoreable (Verovio, Qt) | `s01bin3r`, the same from the cross and the QEMU build | `5wsly27w` | passes |
| libunistring (self-references) | `ggwnrs83`, as the tablet's `make-content-addressed` | | |

reScoreable's cross build is byte-identical to its QEMU build (same NAR
hash). The cross build took 27 minutes on 2 cores; under QEMU it was most
of a 2.5-hour batch of three packages.

## Chains (2026-12-20)

`chain.nix` (`--argstr src` an rMlib-Paper-Pro checkout): rMlib-Paper-Pro and an app built on it (its example,
rmlib-hello), both content-addressed, both cross-compiled with
`reNix.lib.cross` and published. Nix fetches a CA derivation's inputs before
its output, so every input no cache has must be published too, in
dependency order:

- An app's cross build links against its library's **published CA path**,
  as the native app links against the native library's (the same path, when
  the builds are identical). `publish.sh` records each CA path in
  `CACHE/renix-published.json`, and the expression reads it.
- An app's native derivation refers to its library's output by a
  *placeholder*: resolving it replaces the placeholder with the path.
  Nix gives the placeholder (`builtins.outputOf`, `dynamic-derivations`
  enabled in the private store only), and `deploy/resolve.py` replaces it, as
  Nix's own resolution does.
- `verify.sh` on the app: a fresh store substitutes rMlib through its entry,
  resolves the app itself, and finds the app's entry under the key
  `publish.sh` computed. Passed, building nothing.

Cross builds run in the private store, where the published CA paths are:
Nix 2.34 (the PC's) rejects 2.36's CA paths with self-references, since it
hashes those differently.

## Gotchas

- The tooling must run the tablets' Nix version: 2.34 and 2.36 give
  different CA paths for outputs with self-references (2.34 doesn't record
  their offsets), and 2.36 moved realisations to `build-trace-v2/`.
- Nix caches a substituter's missing build trace entries: a new cache URL
  (or a cleared cache directory) is needed after publishing to the same one.
- A binary cache holds whole closures, so the native references (glibc,
  Qt...) are copied into it too. Pushing straight to the tablet
  (`ssh-ng://`) would send only what's missing.
- Nix downloads a CA derivation's build inputs before it looks for its
  output, so the tablet fetches the build-time closure (cmake, Qt...) from
  cache.nixos.org even when it substitutes the result.
- Paths built in the private store can't be run from the PC (they live
  under its root); `publish.sh` builds its Python with the PC's Nix.

## What came of it

`renix-deploy` pushes straight to the tablet, the build trace entries
included, instead of a file cache. The xovi extensions are built by CI
instead. reTerm deploys, but isn't byte-identical (above).
