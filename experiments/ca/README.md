# Experiment: cross builds as content-addressed native builds

The question: can a PC cross-compile a package at full speed, and have a
tablet use that result as if it had built the package natively, so the
tablet never compiles it but still could?

Answer, for reChords (2026-12-19): **yes**.

## What was done

1. **A cross build that's byte-identical to the native one**
   (`laptop-flake.nix`). Cross-compiling as nixpkgs does by default differs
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
   The cross build took 52 s against 137 s under QEMU.

2. **The same content-addressed path on both sides.** With
   `__contentAddressed = true`, the Pro's native build of reChords and a CA
   copy of the laptop's cross build both land at
   `/nix/store/4rvfq9q8...-rechords-...`. `capath.py` computes that path on
   the laptop from the cross build alone (Nix's makeFixedOutputPath: NAR,
   SHA-256, "source" type with references).

3. **The key.** Nix 2.36 keys realisations by the *resolved* derivation: each
   input derivation replaced by its output path in `inputs.srcs`. For a leaf
   whose inputs are all input-addressed (nixpkgs), that's a JSON transform of
   the derivation; `nix derivation add --dry-run` then gives its path, which
   matched the Pro's.

4. **Publishing** (`publish.py`): a file binary cache with the NAR, a narinfo
   under the CA path (`CA: fixed:r:sha256:...`; content-addressed paths need
   no signature), and `build-trace-v2/<resolved drv>/out.doi`:
   `{"outPath": ..., "signatures": ["<key>:<base64>"]}`. The signature is
   ed25519 over `{"key":{"drvPath":...,"outputName":"out"},"value":{"outPath":...}}`
   (compact, keys sorted).

5. **The test** (`tablet-test.sh`, on the Pro): delete the output and its
   realisations, then `nix build` the native CA derivation with the cache as
   a substituter and its key trusted. It downloaded reChords in 12 s instead
   of building it (66 s), recorded the signed realisation, and
   `nix store verify` passed.

## Gotchas

- The laptop's Nix (2.34) and the tablets' (2.36) differ: 2.36 keys
  realisations by resolved drv path, under `build-trace-v2/`, and its local
  table is `BuildTraceV3`. The tooling must use the tablets' Nix version.
- Nix caches a substituter's missing realisations: a new cache URL (or a
  cleared `~/.cache/nix`) is needed after publishing to the same one.
- The laptop's nix-daemon has `ca-derivations` off, so it can't build CA
  derivations itself; `nix eval --read-only` still computes their paths, and
  nothing here needed the daemon to build one.

- **Self-references** (an output containing its own path) are supported by
  `capath.py`: the hash is taken over the NAR with its own hash zeroed, then
  `|<offset>` for each occurrence, and the path type ends in `:self`. Nix 2.34
  doesn't append the offsets (its RewritingSink never records them), 2.36
  does, so **the two give different CA paths** for such outputs. Checked
  against Nix 2.36's `make-content-addressed` on the Pro (libunistring): same
  path. Not yet tested end to end with a substitution.

## Still open

- Packages whose inputs are content-addressed too: resolving then needs their
  realisations.
- Checking it on bigger packages (reScoreable, reTerm), then turning it into
  `renix-deploy`/`renix-publish`.
