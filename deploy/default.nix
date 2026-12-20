# renix-deploy, as a package for any system (see deploy.sh)
{ writeShellApplication, openssh, gnutar, python3 }:

writeShellApplication {
  name = "renix-deploy";
  # Python signs the build trace entries (sign-trace.py)
  runtimeInputs = [ openssh gnutar (python3.withPackages (p: [ p.pynacl ])) ];
  runtimeEnv = {
    RENIX_DEPLOY_LIB = ./.;
    RENIX_NIX_VERSION = (builtins.fromJSON (builtins.readFile ../nix.json)).version;
  };
  text = builtins.readFile ./deploy.sh;
}
