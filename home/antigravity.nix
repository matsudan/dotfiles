{ config, ... }:
{
  home.file.".gemini/config/plugins/dev-workflow".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/ws/matsudan/dotfiles/home/antigravity/plugins/dev-workflow";
}
