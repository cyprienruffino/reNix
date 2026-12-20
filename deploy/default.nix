# renix-deploy, as a package for any system (see deploy.sh)
{ writeShellApplication, openssh, gnutar, python3 }:

let
  nixJson = builtins.fromJSON (builtins.readFile ../nix.json);
in
writeShellApplication {
  name = "renix-deploy";
  # Python signs the build trace entries (sign-trace.py)
  runtimeInputs = [ openssh gnutar (python3.withPackages (p: [ p.pynacl ])) ];
  runtimeEnv = {
    RENIX_DEPLOY_LIB = ./.;
    RENIX_NIX_VERSION = nixJson.version;
    RENIX_CACHE_URL = nixJson.cache-url;
    RENIX_CACHE_KEY = nixJson.cache-key;
  };
  text = builtins.readFile ./deploy.sh;
}
