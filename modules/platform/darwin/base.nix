{ config, inputs, ... }:
let
  flake = config.flake;
in
{
  flake.modules.darwin."feature/base" =
    {
      pkgs,
      upkgs,
      ...
    }:
    {
      imports = [
        inputs.home-manager.darwinModules.home-manager
        inputs.sops-nix.darwinModules.sops
      ];

      home-manager = {
        useGlobalPkgs = true;
        useUserPackages = true;
        backupFileExtension = "backup";
        extraSpecialArgs = {
          inherit upkgs;
        };
      };

      ids.gids.nixbld = 30000;

      nixpkgs = {
        config = {
          allowUnfree = true;
          permittedInsecurePackages = [
            "electron-39.8.10"
          ];
        };
        overlays = [
          (_final: prev: {
            python3Packages = prev.python3Packages.overrideScope (
              _pyFinal: pyPrev: {
                ffmpeg-python = pyPrev.ffmpeg-python.overridePythonAttrs (_: {
                  # Work around Darwin check failure in ffmpeg-python
                  # (ffmpeg -version exits with SIGKILL in nixpkgs 25.11).
                  doCheck = false;
                });
              }
            );
          })
        ];
      };

      environment.systemPackages = with pkgs; [
        p7zip
      ];

      security.pam.services.sudo_local.touchIdAuth = true;

      fonts.packages = with pkgs; [
        dejavu_fonts
        jetbrains-mono
        noto-fonts
        nerd-fonts.droid-sans-mono
        ibm-plex
      ];
    };
}
