{ config, inputs, ... }:
let
  flake = config.flake;
in
{
  flake.darwinConfigurations = flake.lib.mkDarwin "aarch64-darwin" "macarius";

  flake.modules.darwin."host/macarius" = { config, ... }: {
    imports = [
      flake.modules.darwin."feature/base"
      flake.modules.darwin."feature/ai"
      flake.modules.darwin."profile/shell"
      flake.modules.darwin."feature/homebrew"
      flake.modules.darwin."feature/secrets"
      flake.modules.darwin."feature/hardware/zapp"
      flake.modules.darwin."feature/virtualization/lima-linux"

      inputs.determinate.darwinModules.default

      flake.modules.darwin."user/monochromatti"
    ];

    determinateNix = {
      enable = true;
      customSettings.trusted-users = [
        "root"
        config.system.primaryUser
      ];
      determinateNixd = {
        builder.state = "enabled";
        garbageCollector.strategy = "automatic";
      };
    };

    # Let nix-darwin adopt the comment-only file created by the installer.
    environment.etc."nix/nix.custom.conf".knownSha256Hashes = [
      "3bd68ef979a42070a44f8d82c205cfd8e8cca425d91253ec2c10a88179bb34aa"
    ];

    sops.secrets.github-token = {
      key = "monochromatti/github-token";
    };

    system.stateVersion = 5;
  };
}
