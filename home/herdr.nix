{ config, pkgs, ... }:
{
  home.packages = [ pkgs.herdr ];

  xdg.configFile."herdr/config.toml".source =
    config.lib.file.mkOutOfStoreSymlink "${config.dotfiles.dir}/home/herdr/config.toml";
}
