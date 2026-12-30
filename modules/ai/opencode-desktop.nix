{
  config,
  inputs,
  lib,
  ...
}:
let
  mkLauncher =
    {
      pkgs,
      name,
      aienv,
      executable,
      settings,
    }:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [ pkgs.azure-cli ];
      text = ''
        unset AZURE_API_KEY
        if ! exports="$(${aienv} --azure)" || ! eval "$exports" || [[ -z "''${AZURE_API_KEY:-}" ]]; then
          echo "Foundry authentication failed; run 'az login' and check keysopenai Key Vault permissions." >&2
          exit 1
        fi
        export FOUNDRY_API_KEY="$AZURE_API_KEY"
        unset exports AZURE_API_KEY AZURE_RESOURCE_NAME
        export RUNE_DIRS_ROOT="''${XDG_STATE_HOME:-$HOME/.local/state}/opencode-foundry"
        export XDG_STATE_HOME="$RUNE_DIRS_ROOT"
        OPENCODE_CONFIG_CONTENT="$(<${settings})"
        export OPENCODE_CONFIG_CONTENT
        exec ${executable} "$@"
      '';
    };
  packagesFor = pkgs: config.flake.packages.${pkgs.stdenv.hostPlatform.system};
in
{
  perSystem =
    {
      pkgs,
      system,
      ...
    }:
    let
      agents = inputs.agents.packages.${system};
      inherit (agents.pi.configuration.agents.modelProviders) openai deepseek;
      settings = (pkgs.formats.json { }).generate "opencode-foundry.json" {
        model = "foundry-openai/${openai.default.model}";
        share = false;
        providers = {
          foundry-openai = {
            name = "Foundry (OpenAI)";
            package = "@opencode/ai/providers/azure/responses";
            env = [ "FOUNDRY_API_KEY" ];
            settings.baseURL = openai.endpoint.v1;
            models = lib.genAttrs openai.models (name: {
              inherit name;
              capabilities = {
                tools = true;
                input = [
                  "text"
                  "image"
                ];
              };
              limit = {
                context = 1050000;
                output = 128000;
              };
            });
          };
          foundry-deepseek = {
            name = "Foundry (DeepSeek)";
            package = "@opencode/ai/providers/openai-compatible";
            env = [ "FOUNDRY_API_KEY" ];
            settings.baseURL = deepseek.endpoint.v1;
            compatibility = {
              reasoningField = "reasoning_content";
              requireReasoning = true;
              maxTokensField = "max_tokens";
            };
            models = lib.genAttrs deepseek.models (name: {
              inherit name;
              capabilities.tools = true;
              limit = {
                context = 1000000;
                output = 384000;
              };
            });
          };
        };
      };
      desktop = pkgs.callPackage ../../packages/opencode-desktop/package.nix { };
      isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
      bundle = "${desktop}/${desktop.bundle}";
      launcherArgs = {
        inherit pkgs settings;
        aienv = lib.getExe agents.aienv;
      };
      launcher = mkLauncher (
        launcherArgs
        // {
          name = "opencode-desktop";
          executable = if isDarwin then "${bundle}/Contents/MacOS/OpenCode" else lib.getExe desktop;
        }
      );
      infoPlist = pkgs.writeText "Info.plist" (
        lib.generators.toPlist { escape = true; } {
          CFBundleIdentifier = "com.fornybar.opencode-foundry";
          CFBundleName = "OpenCode Foundry";
          CFBundleExecutable = "opencode-desktop";
          CFBundleIconFile = "icon.icns";
          CFBundlePackageType = "APPL";
          CFBundleVersion = desktop.version;
        }
      );
    in
    {
      packages =
        lib.optionalAttrs isDarwin {
          opencode = mkLauncher (
            launcherArgs
            // {
              name = "opencode";
              executable = "${bundle}/Contents/Resources/opencode-cli";
            }
          );
        }
        // {
          opencode-desktop =
            pkgs.runCommand "opencode-desktop-foundry-${desktop.version}"
              {
                nativeBuildInputs = lib.optionals isDarwin [
                  pkgs.makeBinaryWrapper
                  pkgs.rcodesign
                ];
                meta.mainProgram = "opencode-desktop";
              }
              (
                ''
                  mkdir -p "$out"
                  ln -s ${launcher}/bin "$out/bin"
                ''
                + lib.optionalString isDarwin ''
                  app="$out/Applications/OpenCode Foundry.app"
                  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
                  cp ${infoPlist} "$app/Contents/Info.plist"
                  cp "${bundle}/Contents/Resources/icon.icns" "$app/Contents/Resources/"
                  makeWrapper ${lib.getExe launcher} "$app/Contents/MacOS/opencode-desktop"
                  rcodesign sign "$app"
                ''
                + lib.optionalString (!isDarwin) ''
                  ln -s ${desktop}/share "$out/share"
                ''
              );
        };

      checks.opencode-desktop-launcher =
        let
          fake = mkLauncher {
            inherit pkgs settings;
            name = "opencode";
            aienv = pkgs.writeShellScript "fake-aienv" ''
              [[ "$1" == --azure ]] || exit 2
              [[ "''${FAIL_AUTH:-}" != 1 ]] || exit 3
              echo "export AZURE_API_KEY='test-key'"
            '';
            executable = pkgs.writeShellScript "fake-opencode" ''
              set -e
              [[ "$FOUNDRY_API_KEY" == test-key && "$1" == 'example argument' ]]
              [[ "$RUNE_DIRS_ROOT" == /example/state/opencode-foundry && "$XDG_STATE_HOME" == "$RUNE_DIRS_ROOT" ]]
              [[ "$OPENCODE_CONFIG_CONTENT" == *foundry-openai/* && "$OPENCODE_CONFIG_CONTENT" != *test-key* ]]
            '';
          };
        in
        pkgs.runCommand "check-opencode-desktop-launcher" { } ''
          XDG_STATE_HOME=/example/state ${lib.getExe fake} 'example argument'
          if FAIL_AUTH=1 AZURE_API_KEY=stale-key ${lib.getExe fake} 'example argument' 2>error; then
            exit 1
          fi
          grep -q 'Foundry authentication failed' error
          touch "$out"
        '';
    };

  flake.modules.hjem."feature/opencode-desktop" = { pkgs, ... }: {
    packages = [ (packagesFor pkgs).opencode-desktop ];
  };

  flake.modules.darwin."feature/opencode-desktop" = { config, pkgs, ... }: {
    users.users.${config.system.primaryUser}.packages = with (packagesFor pkgs); [
      opencode-desktop
      opencode
    ];
  };
}
