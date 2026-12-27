{ lib, pkgs, theme, ... }:
{
  programs.ghostty = {
    enable = true;

    # macOS は公式 .app を使うため設定だけ管理する（nixpkgs の ghostty-bin は使わない）
    package = if pkgs.stdenv.hostPlatform.isDarwin then null else pkgs.ghostty;

    settings = lib.mkMerge [
      {
        theme = theme.ghostty;
        font-family = "JetBrains Mono";
        font-size = 14;

        adjust-cell-height = 5;

        background-opacity = 0.95;
        background-blur = 50;

        window-padding-x = 10;
        window-padding-y = 10;
        window-padding-balance = true;
      }
      (lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
        macos-option-as-alt = true;
        macos-titlebar-style = "transparent";
      })
    ];
  };
}
