# reMarkable's SDK ("codex"), as Vellum's build images have it
# (eeems/remarkable-toolchain:<version>-<device>, in /opt/codex/<device>):
# its cross compiler, the tablet's sysroot, and native tools (qmake, cmake,
# pkg-config...). Built from reMarkable's public installer, for the PC's
# system or an arm64 one.
#
# It's installed for /opt/codex/<device>/<version>, where the images have
# it: its scripts and paths name that folder, not the store path, so it
# runs where a build puts it there (lib/vellum, with bubblewrap), and what
# it builds names the same paths as Vellum's builds.
#
#   (codexSdk { version = "5.8.203"; device = "ferrari"; }).setup
#   # . it to set up the environment, as $ENVIRONMENT_SETUP
# toolchainFeatures: what building it requires of the machine (lib/vellum)
{ lib, stdenvNoCC, fetchurl, python3, file, which, xz, zstd, bubblewrap, toolchainFeatures }:

let
  # Each SDK by version and device, from Vellum's images (Eeems/images):
  # reMarkable's release folder, and the installer's SHA-256 by host
  sdks = {
    "5.8.203" = {
      release = "3.28.0.172";
      ferrari = {
        x86_64 = "4d37b13e673d1963c48e09f1d39182084938bb7990361a54ad73185a49726698";
        aarch64 = "65e5b98f9f7c83d857c5c720f7f6cb2d61fe20f4513dec023ad00aac27c85ae4";
      };
      chiappa = {
        x86_64 = "150826499b9e02b80d1acdfb89cad6b68bcf0b8862fb5258efd90ace115f2d54";
        aarch64 = "ae0dcec8ff161a90f72b5bbeb77f11c5a14c6c6045c1655584561935994c1832";
      };
      tatsu = {
        x86_64 = "3f131c6c989679a3e648ed4325e83b481da55cdb96f5665b413a8fc76b55f10d";
        aarch64 = "90186bbbea7219002ad93b2197c753ac87284bebdde14f8eaeac27dbd9e11fcb";
      };
    };
    "6.0.112" = {
      release = "3.29.1.0";
      ferrari = {
        x86_64 = "e517362f102f77e0b140c0ed53a74bea8a3e6fe4048199ea44df7d9af2683ebb";
        aarch64 = "83127c0bcfe69265aabec378190dbe36e9903dd2986c0c17093fbd24901d1efc";
      };
      chiappa = {
        x86_64 = "0e0c1ac4e432de1aada25109e17c2b70a3be3080bd08fda9cc09f080a3434186";
        aarch64 = "6448961ed87453e7e79a621e05944a9d571949e1d8ec8d7f13b429e4fcf31bce";
      };
      tatsu = {
        x86_64 = "00d890c04cb08daabd48d7e5f63b02b3e8d1d707efecbe0923cf869c6aaabe21";
        aarch64 = "b636ca19b813b9ebcb860cec5e77c6d5d604198063191a456544d6967626373b";
      };
    };
  };
in
{ version, device }:

let
  # Its environment script's name, by device (the tablet's CPU), for
  # images that give it as $ENVIRONMENT_SETUP
  setupNames = {
    ferrari = "environment-setup-cortexa53-crypto-remarkable-linux";
    chiappa = "environment-setup-cortexa55-remarkable-linux";
  };
  sdk = sdks.${version} or (throw "reNix: no reMarkable SDK ${version} known (vellum/toolchains/codex-sdk.nix)");
  host = stdenvNoCC.buildPlatform.parsed.cpu.name;
  hash = sdk.${device}.${host} or (throw "reNix: no reMarkable SDK ${version} for ${device} on ${host}");
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "remarkable-sdk-${device}";
  inherit version;

  # Its download too (500 MB+) needs toolchainFeatures
  src = (fetchurl {
    url = "https://storage.googleapis.com/remarkable-codex-toolchain/${sdk.release}/remarkable-production-image-${version}-${device}-public-${host}-toolchain.sh";
    sha256 = hash;
  }).overrideAttrs { requiredSystemFeatures = toolchainFeatures; };

  # Its archive is xz (5.x) or zstd (6.x)
  nativeBuildInputs = [ python3 file which xz zstd bubblewrap ];
  dontUnpack = true;
  # It's prebuilt and relocated by its own installer: nothing to patch
  dontFixup = true;
  requiredSystemFeatures = toolchainFeatures;

  installPhase = ''
    runHook preInstall
    # Its own installer: it unpacks, then relocates its binaries to $out.
    # Its post-relocation scripts start with #!/usr/bin/env, which builds
    # don't have: they get the interpreters' paths just before they run.
    marker=$(grep -na -m1 '^MARKER:$' $src | cut -d: -f1)
    head -n "$marker" $src | sed '/^post_relocate="\$target_sdk_dir\/post-relocate-setup.sh"$/i \
    for s in "$native_sysroot"/post-relocate-setup.d/*; do sed -i "1s|^#! */usr/bin/env  *python3|#!${python3}/bin/python3|; 1s|^#! */usr/bin/env  *sh$|#!/bin/sh|" "$s"; done' > installer.sh
    grep -q 'post-relocate-setup.d/\*' installer.sh
    tail -n +"$((marker + 1))" $src >> installer.sh
    # Into $out, seen at /opt/codex/<device>/<version>
    mkdir -p $out
    bwrap --die-with-parent --tmpfs / \
      --bind /nix /nix --bind "$NIX_BUILD_TOP" "$NIX_BUILD_TOP" \
      --dev /dev --proc /proc --tmpfs /tmp --ro-bind /etc /etc --ro-bind /bin /bin \
      --bind $out ${finalAttrs.passthru.installDir} --chdir "$PWD" -- \
      sh installer.sh -y -d ${finalAttrs.passthru.installDir}
    runHook postInstall
  '';

  passthru = {
    inherit device;
    # Where it's installed for, as Vellum's images have it
    installDir = "/opt/codex/${device}/${version}";
    # The script to source, as Vellum's images' $ENVIRONMENT_SETUP
    setup = "${finalAttrs.passthru.installDir}/${setupNames.${device} or (throw "reNix: no environment script known for ${device}'s SDK")}";
  };

  meta = {
    description = "reMarkable's SDK ${version} for ${device}";
    homepage = "https://developer.remarkable.com/documentation/sdk";
    platforms = [ "x86_64-linux" "aarch64-linux" ];
  };
})
