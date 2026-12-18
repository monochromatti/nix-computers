{ ... }:
{
  perSystem = { pkgs, lib, ... }: {
    pi.extensions = [
      (pkgs.stdenv.mkDerivation {
        pname = "pi-ponytail";
        version = "5.4.0";

        src = pkgs.fetchFromGitHub {
          owner = "DietrichGebert";
          repo = "ponytail";
          rev = "4b36f09c2754e7663f93afe1ee8b79b684e59356";
          hash = "sha256-kNRJM+H0I8UQxFu32lFKUZIgwU7jwZzi5vlVH7XzuAg=";
        };

        dontConfigure = true;
        dontBuild = true;

        installPhase = ''
          mkdir -p "$out"
          cp -R ./. "$out/"
          for f in "$out"/skills/ponytail-*/SKILL.md; do
            sed -i "0,/^---$/s//---\ndisable-model-invocation: true/" "$f"
          done
        '';

        meta = {
          description = "Minimalism mode for Pi and other AI coding agents";
          homepage = "https://github.com/DietrichGebert/ponytail";
          license = lib.licenses.mit;
        };
      })
    ];
  };
}
