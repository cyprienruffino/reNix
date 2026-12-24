# rmfakecloud (https://github.com/ddvk/rmfakecloud): syncing with your own
# server instead of reMarkable's cloud.
#
#   remarkable.rmfakecloud = {
#     enable = true;
#     url = "https://rmfakecloud.example.com";
#   };
#
# This installs the rmfakecloud-installer AppLoad app
# (https://github.com/cyprienruffino/rmfakecloud-installer), with
# rmfakecloud-proxy, and the proxy's config. A switch never changes the
# system: the app does, when you tap it, as it changes things outside /home
# (a service, /etc/hosts entries, a trusted CA, on the root filesystem). It
# switches back to reMarkable's cloud the same way. An OS update removes
# them: tap the app again afterwards.
{ config, lib, renix, ... }:

let
  cfg = config.remarkable.rmfakecloud;
  state = "/home/root/.local/state/rmfakecloud-installer";
in
{
  options.remarkable.rmfakecloud = {
    enable = lib.mkEnableOption "the rmfakecloud-installer app, to sync with an rmfakecloud server";
    url = lib.mkOption {
      type = lib.types.str;
      example = "https://rmfakecloud.example.com";
      description = "The rmfakecloud server's address, as the tablet reaches it (its STORAGE_URL)";
    };
    clientCertificate = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/home/root/.config/rmfakecloud-installer/client.crt";
      description = ''
        A client certificate the proxy presents to the server (mTLS, e.g.
        behind Cloudflare), with clientKey: their paths on the tablet. Not
        from Nix, since the store is readable by all
      '';
    };
    clientKey = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "The client certificate's key: its path on the tablet";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [{
      assertion = (cfg.clientCertificate == null) == (cfg.clientKey == null);
      message = "remarkable.rmfakecloud: set both clientCertificate and clientKey, or neither";
    }];

    remarkable.packages.rmfakecloud-installer = renix.renixPackages.rmfakecloud-installer;
    remarkable.appload.apps.rmfakecloud-installer.package =
      config.remarkable.packages.rmfakecloud-installer.package;

    # The proxy's config (rmfakecloud-proxy -c): its certificate, generated
    # on the tablet by the app
    home.file.".config/rmfakecloud-installer/proxy.yaml".text = ''
      upstream: ${builtins.toJSON cfg.url}
      addr: 127.0.0.1:443
      cert: ${state}/proxy.bundle.crt
      key: ${state}/proxy.key
    '' + lib.optionalString (cfg.clientCertificate != null) ''
      client_cert: ${builtins.toJSON cfg.clientCertificate}
      client_key: ${builtins.toJSON cfg.clientKey}
    '';
  };
}
