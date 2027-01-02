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
      gatewayToken,
      executable,
      settings,
    }:
    pkgs.writeShellApplication {
      inherit name;
      text = ''
        if ! ${gatewayToken} >/dev/null; then
          echo "AI Gateway authentication failed; run '${gatewayToken} --login'." >&2
          exit 1
        fi
        export RUNE_DIRS_ROOT="''${XDG_STATE_HOME:-$HOME/.local/state}/opencode-foundry"
        export XDG_STATE_HOME="$RUNE_DIRS_ROOT"
        config_source="''${OPENCODE_CONFIG_DIR:-''${XDG_CONFIG_HOME:-$HOME/.config}/opencode}"
        export OPENCODE_CONFIG_DIR="$RUNE_DIRS_ROOT/config/opencode"
        mkdir -p "$OPENCODE_CONFIG_DIR"
        for entry in "$config_source"/* "$config_source"/.[!.]* "$config_source"/..?*; do
          [[ -e "$entry" || -L "$entry" ]] || continue
          case "''${entry##*/}" in
            service.json|service-*.json) continue ;;
          esac
          target="$OPENCODE_CONFIG_DIR/''${entry##*/}"
          if [[ ! -e "$target" && ! -L "$target" ]]; then
            ln -s "$entry" "$target" || [[ -e "$target" || -L "$target" ]]
          fi
        done
        if ! (set -C; printf '{"port":49375}\n' > "$OPENCODE_CONFIG_DIR/service.json") 2>/dev/null; then
          [[ -f "$OPENCODE_CONFIG_DIR/service.json" ]]
        fi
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
        agents = {
          build.model = "foundry-openai/${openai.default.model}";
          plan.model = "foundry-openai/${openai.default.model}";
        };
        share = false;
        identities.foundry = {
          type = "command";
          name = "AI Gateway";
          command = [ (lib.getExe agents.ai-gateway-token) ];
        };
        policies = [
          {
            action = "provider.use";
            resource = "*";
            effect = "deny";
          }
          {
            action = "provider.use";
            resource = "foundry-openai";
            effect = "allow";
          }
          {
            action = "provider.use";
            resource = "foundry-deepseek";
            effect = "allow";
          }
        ];
        providers = {
          foundry-openai = {
            name = "Foundry (OpenAI)";
            package = "@opencode/ai/providers/openai/responses";
            identity = "foundry";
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
            identity = "foundry";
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
        gatewayToken = lib.getExe agents.ai-gateway-token;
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
            gatewayToken = pkgs.writeShellScript "fake-gateway-token" ''
              [[ "$#" == 0 && "''${FAIL_AUTH:-}" != 1 ]] || exit 1
              echo test-key
            '';
            executable = pkgs.writeShellScript "fake-opencode" ''
              set -e
              [[ "$1" == 'example argument' ]]
              [[ "$RUNE_DIRS_ROOT" == "$TEST_STATE/opencode-foundry" && "$XDG_STATE_HOME" == "$RUNE_DIRS_ROOT" ]]
              [[ "$OPENCODE_CONFIG_DIR" == "$RUNE_DIRS_ROOT/config/opencode" ]]
              [[ "$(cat "$OPENCODE_CONFIG_DIR/service.json")" == '{"port":49375}' ]]
              [[ "$(cat "$OPENCODE_CONFIG_DIR/opencode.json")" == user-config ]]
              [[ "$OPENCODE_CONFIG_CONTENT" != *test-key* ]]
              ${lib.getExe pkgs.jq} -e '
                .identities.foundry.type == "command" and
                (.identities.foundry.command[0] | endswith("/bin/ai-gateway-token")) and
                .providers["foundry-openai"].identity == "foundry" and
                .providers["foundry-deepseek"].identity == "foundry" and
                .agents.build.model == .model and .agents.plan.model == .model and
                .policies == [
                  {"action":"provider.use","resource":"*","effect":"deny"},
                  {"action":"provider.use","resource":"foundry-openai","effect":"allow"},
                  {"action":"provider.use","resource":"foundry-deepseek","effect":"allow"}
                ]
              ' <<< "$OPENCODE_CONFIG_CONTENT" >/dev/null
            '';
          };
        in
        pkgs.runCommand "check-opencode-desktop-launcher" { } ''
          export TEST_STATE="$TMPDIR/state" XDG_STATE_HOME="$TMPDIR/state" XDG_CONFIG_HOME="$TMPDIR/config"
          mkdir -p "$XDG_CONFIG_HOME/opencode"
          echo user-config > "$XDG_CONFIG_HOME/opencode/opencode.json"
          echo original-service > "$XDG_CONFIG_HOME/opencode/service.json"
          ${lib.getExe fake} 'example argument'
          ${lib.getExe fake} 'example argument'
          test "$(cat "$XDG_CONFIG_HOME/opencode/service.json")" = original-service
          if FAIL_AUTH=1 ${lib.getExe fake} 'example argument' 2>error; then
            exit 1
          fi
          grep -q 'AI Gateway authentication failed' error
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
