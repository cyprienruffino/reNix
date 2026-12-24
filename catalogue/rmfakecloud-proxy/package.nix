# rmfakecloud-proxy: the HTTPS proxy that sends a tablet's cloud requests,
# addressed to reMarkable's servers, to an rmfakecloud server instead.
# rmfakecloud-installer runs it as a service.
{ lib, buildGoModule, fetchFromGitHub, ... }:

buildGoModule rec {
  pname = "rmfakecloud-proxy";
  version = "0.0.11";

  src = fetchFromGitHub {
    owner = "ddvk";
    repo = "rmfakecloud-proxy";
    rev = "v${version}";
    hash = "sha256-uxxsQxOcy0b2p7bzVE9yO3l/Ax4XRRKHoLeXW/u1NcA=";
  };

  vendorHash = "sha256-iu2QE+vvenFWpOOz1NHVQHudiWkvkKqZvD4ZX4Xa1sY=";

  # HTTP/1.1 only towards the tablet. Over HTTP/2, the sync's parallel
  # uploads share one connection, whose 1 MB receive buffer the proxy
  # empties only as fast as the tablet's Wi-Fi sends upstream: uploads
  # left waiting send nothing, and the tablet aborts any upload idle for
  # 30 s. Over HTTP/1.1 each upload has its own connection. (The proxy
  # still speaks HTTP/2 to the server.)
  postPatch = ''
    substituteInPlace main.go --replace-fail \
      '		Addr: cfg.Addr,' \
      '		Addr: cfg.Addr,
    		TLSNextProto: map[string]func(*http.Server, *tls.Conn, http.Handler){},'
  '';

  # version.go, which upstream generates from git (go generate)
  preBuild = ''
    cat > version.go <<EOF
    package main

    const Version = "rmfakecloud-proxy ${version}\nhttps://github.com/ddvk/rmfakecloud-proxy"
    EOF
  '';
  subPackages = [ "." ];
  # Static, without glibc: no cgo, and Go's own linker (nixpkgs' Go links
  # with the C toolchain's by default, which brings in libc)
  env.CGO_ENABLED = "0";
  ldflags = [ "-s" "-w" "-linkmode=internal" ];

  # Its Go module is named after the project it forked (secure)
  postInstall = ''
    mv $out/bin/secure $out/bin/rmfakecloud-proxy
  '';

  meta = {
    description = "HTTPS proxy for rmfakecloud";
    homepage = "https://github.com/ddvk/rmfakecloud-proxy";
    license = lib.licenses.mit;
    platforms = [ "aarch64-linux" ];
    mainProgram = "rmfakecloud-proxy";
  };
}
