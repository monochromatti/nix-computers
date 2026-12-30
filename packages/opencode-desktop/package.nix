{ pkgs, lib }:
let
  version = "2.7.0";
  inherit (pkgs.stdenv.hostPlatform) system isDarwin;
  inherit (lib) getExe;
  asset =
    {
      aarch64-darwin = {
        name = "mac-arm64.zip";
        hash = "sha256-C13vus2m8Ku0gqnM8fKqclw+pnyET47kByY0iEuxvu4=";
      };
      aarch64-linux = {
        name = "linux-arm64.AppImage";
        hash = "sha256-iu7DkGHXRXWVr/KBH2W8U3EJdIv2s8LlcGRkMKX44ng=";
      };
      x86_64-linux = {
        name = "linux-x86_64.AppImage";
        hash = "sha256-v4D6YtyK75C4apoYkZHQSWbDNrh247uTjisd9bM1+W8=";
      };
    }
    .${system};
  pname = "opencode-desktop";
  src = pkgs.fetchurl {
    url = "https://github.com/anomalyco/opencode/releases/download/v${version}/${pname}-${asset.name}";
    inherit (asset) hash;
  };
  appimage = pkgs.appimageTools.extract { inherit pname src version; };
  runner = pkgs.appimageTools.wrapAppImage {
    inherit pname version;
    src = appimage;
    extraPkgs =
      p: with p; [
        alsa-lib
        libgbm
        libxkbcommon
        openssl
        sqlite
        vulkan-loader
        wayland
        zstd
      ];
    meta.mainProgram = pname;
  };
  desktopEntry = pkgs.makeDesktopItem {
    name = "ai.opencode.desktop";
    desktopName = "OpenCode Foundry";
    exec = "opencode-desktop %u";
    icon = pname;
    startupWMClass = "ai.opencode.desktop";
    categories = [ "Development" ];
  };
in
pkgs.runCommand "${pname}-upstream-${version}"
  {
    inherit version;
    nativeBuildInputs = lib.optional isDarwin pkgs.unzip;
    dontFixup = true;
    meta.mainProgram = pname;
    passthru = lib.optionalAttrs isDarwin {
      bundle = "libexec/OpenCode.app";
    };
  }
  (
    if isDarwin then
      ''
        mkdir -p "$out/libexec"
        unzip -q ${src} -d "$out/libexec"
      ''
    else
      ''
        mkdir -p "$out/bin" "$out/share"
        ln -s ${getExe runner} "$out/bin/opencode-desktop"
        ln -s ${desktopEntry}/share/applications "$out/share/applications"
        ln -s ${appimage}/usr/share/icons "$out/share/icons"
      ''
  )
