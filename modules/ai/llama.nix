{
  config,
  inputs,
  ...
}:
let
  lib = inputs.nixpkgs.lib;
  flake = config.flake;
  llamaPort = 9931;
  llamaBaseUrl = "http://127.0.0.1:${toString llamaPort}";
in
{
  options.nixComputers.ai.llamaBaseUrl = lib.mkOption {
    type = lib.types.str;
    default = llamaBaseUrl;
    description = "Base URL of the local llama.cpp router server.";
  };

  config = {
    perSystem =
      {
        pkgs,
        upkgs,
        ...
      }:
      let
        # Metal is enabled by default on Darwin; Vulkan avoids needing nvidia_uvm on firefly.
        llamaCpp = if pkgs.stdenv.isDarwin then upkgs.llama-cpp else upkgs.llama-cpp-vulkan;

        presetsFile = pkgs.writeText "llama-presets.ini" ''
          version = 1

          [*]
          jinja = true
          flash-attn = on
          cache-type-k = q8_0
          cache-type-v = q8_0
          parallel = 1
          sleep-idle-seconds = 600
          ctx-checkpoints = 32

          [qwen4-35b-a3b]
          hf-repo = unsloth/Qwen4-35B-A3B-GGUF:UD-IQ4_XS
          load-mode = mmap
          lazy-mode = on
          override-tensor = per_layer_token_embd=CPU
          spec-type = draft-mtp
          spec-draft-n-max = 2
          ctx-size = 65536
          batch-size = 2048
          ubatch-size = 512
          temp = 1.0
          top-p = 0.95
          top-k = 20
          min-p = 0.0
        '';
      in
      {
        packages.llama-cpp = llamaCpp;

        packages.llama-router = pkgs.writeShellApplication {
          name = "llama-router";
          runtimeInputs = [ llamaCpp ];
          text = ''
            export SSL_CERT_FILE="''${SSL_CERT_FILE:-${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt}"
            exec llama-server \
              --models-preset ${presetsFile} \
              --models-max 1 \
              --host 127.0.0.1 \
              --port ${toString llamaPort} \
              --cors-origins localhost \
              "$@"
          '';
        };
      };

    flake.modules.darwin."feature/ai" =
      {
        pkgs,
        lib,
        ...
      }:
      let
        llamaRouter = lib.attrByPath [
          "packages"
          pkgs.stdenv.hostPlatform.system
          "llama-router"
        ] null flake;
      in
      {
        launchd.user.agents.llama-router = lib.mkIf (llamaRouter != null) {
          serviceConfig = {
            ProgramArguments = [ "${llamaRouter}/bin/llama-router" ];
            RunAtLoad = true;
            KeepAlive = true;
            # Avoid macOS background QoS throttling during Metal inference.
            ProcessType = "Interactive";
            StandardOutPath = "/tmp/llama-router.log";
            StandardErrorPath = "/tmp/llama-router.log";
          };
        };
      };

    flake.modules.nixos."feature/ai" =
      {
        pkgs,
        lib,
        ...
      }:
      let
        llamaRouter = lib.attrByPath [
          "packages"
          pkgs.stdenv.hostPlatform.system
          "llama-router"
        ] null flake;
      in
      {
        systemd.user.services.llama-router = lib.mkIf (llamaRouter != null) {
          description = "llama.cpp router server for local LLMs";
          wantedBy = [ "default.target" ];
          after = [ "network-online.target" ];
          serviceConfig = {
            ExecStart = "${llamaRouter}/bin/llama-router";
            Restart = "on-failure";
            RestartSec = 3;
          };
        };
      };
  };
}
