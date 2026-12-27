{ pkgs, username, ... }:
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
    ./yazi.nix
    ./zsh.nix
  ];

  home.username = username;
  home.homeDirectory = if pkgs.stdenv.hostPlatform.isDarwin then "/Users/${username}" else "/home/${username}";

  home.stateVersion = "26.05";

  programs.home-manager.enable = true;

  home.sessionPath = [
    "$HOME/.elan/bin"
  ];

  home.sessionVariables = {
    PAGER = "less";
    LESS = "-FRX";
  };
}
