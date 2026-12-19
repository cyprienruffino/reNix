# renix-deploy, as a package for any system (see deploy.sh)
{ writeShellApplication, openssh }:

writeShellApplication {
  name = "renix-deploy";
  runtimeInputs = [ openssh ];
  text = builtins.readFile ./deploy.sh;
}
