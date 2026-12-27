{
  config,
  lib,
  pkgs,
  username,
  ...
}:
{
  imports = [
    ./antigravity.nix
    ./ghostty.nix
    ./git.nix
    ./herdr.nix
    ./neovim.nix
    ./opencode.nix
    ./starship.nix
    ./tools.nix
    ./zsh.nix
  ];

  options.dotfiles.dir = lib.mkOption {
    type = lib.types.str;
    default = "${config.home.homeDirectory}/ws/matsudan/dotfiles";
    description = "Local checkout path of this dotfiles repository for mkOutOfStoreSymlink.";
  };

  config = {
    home.username = username;
    home.homeDirectory =
      if pkgs.stdenv.hostPlatform.isDarwin then "/Users/${username}" else "/home/${username}";

    home.stateVersion = "26.05";

    programs.home-manager.enable = true;

    home.sessionPath = [
      "$HOME/.local/bin"
      "$HOME/.cargo/bin"
      "$HOME/.elan/bin"
    ];

    home.sessionVariables = {
      PAGER = "less";
      LESS = "-FRX";
    };
  };
}
