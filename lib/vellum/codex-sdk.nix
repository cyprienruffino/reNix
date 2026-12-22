# reMarkable's SDK ("codex"), as Vellum's build images have it
# (eeems/remarkable-toolchain:<version>-<device>, in /opt/codex/<device>):
# its cross compiler, the tablet's sysroot, and native tools (qmake, cmake,
# pkg-config...). Built from reMarkable's public installer, for the PC's
# system or an arm64 one.
#
#   (codexSdk { version = "5.8.203"; device = "ferrari"; }).setup
#   # . it to set up the environment, as $ENVIRONMENT_SETUP
{ lib, stdenvNoCC, fetchurl, python3, file, which, xz }:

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
    };
  };
in
{ version, device }:

let
  # Its environment script's name, by device (the tablet's CPU)
  setupNames = {
    ferrari = "environment-setup-cortexa53-crypto-remarkable-linux";
    chiappa = "environment-setup-cortexa55-remarkable-linux";
  };
  sdk = sdks.${version} or (throw "reNix: no reMarkable SDK ${version} known (lib/vellum/codex-sdk.nix)");
  host = stdenvNoCC.buildPlatform.parsed.cpu.name;
  hash = sdk.${device}.${host} or (throw "reNix: no reMarkable SDK ${version} for ${device} on ${host}");
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "remarkable-sdk-${device}";
  inherit version;

  src = fetchurl {
    url = "https://storage.googleapis.com/remarkable-codex-toolchain/${sdk.release}/remarkable-production-image-${version}-${device}-public-${host}-toolchain.sh";
    sha256 = hash;
  };

  nativeBuildInputs = [ python3 file which xz ];
  dontUnpack = true;
  # It's prebuilt and relocated by its own installer: nothing to patch
  dontFixup = true;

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
    sh installer.sh -y -d $out
    runHook postInstall
  '';

  passthru = {
    inherit device;
    # Where its installer puts it by default, and Vellum's images have it
    installDir = "/opt/codex/${device}/${version}";
    # The script to source, as Vellum's images' $ENVIRONMENT_SETUP
    setup = "${finalAttrs.finalPackage}/${setupNames.${device}}";
  };

  meta = {
    description = "reMarkable's SDK ${version} for ${device}";
    homepage = "https://developer.remarkable.com/documentation/sdk";
    platforms = [ "x86_64-linux" "aarch64-linux" ];
  };
})
