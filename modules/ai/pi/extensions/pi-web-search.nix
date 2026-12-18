{ ... }:
{
  perSystem = { pkgs, lib, ... }: {
    pi.extensions = [
      (pkgs.stdenv.mkDerivation {
        pname = "pi-web-search";
        version = "1.7.0";

        src = pkgs.fetchFromGitHub {
          owner = "ttttmr";
          repo = "pi-web-search";
          rev = "9442b123c9dc56fcc659cdd013c9e6da0374235e";
          hash = "sha256-PWKlEF8bn89VIvSdXkSr6uBT2d8J45SWcmCCOJc0scU=";
        };

        nativeBuildInputs = [ pkgs.jq ];
        dontConfigure = true;
        dontBuild = true;
        installPhase = ''
          mkdir -p "$out"
          cp -R ./. "$out/"
          jq '.peerDependencies |= with_entries(.value = "*")' package.json > "$out/package.json"
        '';

        meta = {
          description = "Provider-native web search for Pi";
          homepage = "https://github.com/ttttmr/pi-web-search";
          license = lib.licenses.mit;
        };
      })
    ];
  };
}
