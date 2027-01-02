{ ... }:
{
  flake.modules.darwin."feature/homebrew" = {
    homebrew = {
      enable = true;
      onActivation = {
        autoUpdate = true;
        upgrade = true;
        cleanup = "zap";
      };
      brews = [ "tw93/tap/mole" ];
      casks = [
        "anomalyco/tap/hex"
        "chatgpt"
        "discord"
        "zotero"
        "affinity-designer"
        "affinity-photo"
        "affinity-publisher"
        "spotify"
        "obsidian"
        "raycast"
        "zoom"
        "vlc"
        "transmission"
        "keka"
        "soundsource"
        "loop"
        "mullvad-vpn"
        "protonvpn"
        "bitwarden"
      ];
    };
  };
}
