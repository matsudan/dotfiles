{ config, ... }:
{
  home.file.".gemini/config/plugins/dev-workflow".source =
    config.lib.file.mkOutOfStoreSymlink "${config.dotfiles.dir}/home/antigravity/plugins/dev-workflow";
}
