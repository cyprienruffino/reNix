# Fetches that several packages' fixes use (vellum/fixes.nix): each gives
# { hash, tools, fetch, use } (lib/vellum)
{ lib, pkgs }:

rec {
  # A git checkout that a recipe's prepare() makes (prepare() doesn't run:
  # it downloads), with its submodules and Git LFS files, without .git
  gitCheckout = { hash, url, rev, dir, lfs ? false }: {
    inherit hash;
    tools = [ pkgs.git ] ++ lib.optional lfs pkgs.git-lfs;
    fetch = ''
      export HOME=$TMPDIR
      git init -q $out
      cd $out
      ${lib.optionalString lfs "git lfs install --local"}
      git remote add origin ${url}
      git fetch -q --depth 1 origin ${rev}
      git checkout -q FETCH_HEAD
      git submodule -q update --init --recursive --depth 1
      ${lib.optionalString lfs "git lfs pull"}
      find . -name .git -prune -exec rm -rf {} +
    '';
    use = fetched: ''
      cp -r ${fetched} "$srcdir"/${dir}
      chmod -R u+w "$srcdir"/${dir}
    '';
  };
  # rM2-stuff, and the archives its CMake downloads (FetchContent), which
  # its CMake files then take from the store

  rM2-stuff = hash: let
    checkout = gitCheckout {
      inherit hash;
      url = "https://github.com/timower/rM2-stuff.git";
      rev = "refs/tags/v0.1.4";
      dir = "rM2-stuff-0.1.4";
      lfs = true;
    };
    archives = {
      frida = "https://github.com/frida/frida/releases/download/16.1.4/frida-gum-devkit-16.1.4-linux-arm64.tar.xz";
      utfcpp = "https://github.com/nemtrif/utfcpp/archive/refs/tags/v4.0.0.tar.gz";
      expected = "https://github.com/TartanLlama/expected/archive/refs/tags/v1.1.0.tar.gz";
      catch2 = "https://github.com/catchorg/Catch2/archive/refs/tags/v3.4.0.tar.gz";
    };
  in checkout // {
    tools = checkout.tools ++ [ pkgs.curl ];
    fetch = checkout.fetch + lib.concatStrings (lib.mapAttrsToList (name: url: ''
      mkdir -p downloads
      curl -Lfso downloads/${name}-${baseNameOf url} ${url}
    '') archives);
    use = fetched: checkout.use fetched + lib.concatStrings (lib.mapAttrsToList (name: url: ''
      sed -i 's|URL [^ )]*${baseNameOf url}|URL ${fetched}/downloads/${name}-${baseNameOf url}|; s|URL "''${URL}"|URL ${fetched}/downloads/frida-${baseNameOf archives.frida}|' \
        "$srcdir"/rM2-stuff-0.1.4/vendor/${name}/CMakeLists.txt
    '') archives);
  };

}
