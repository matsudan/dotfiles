{ pkgs, ... }:
{
  home.packages = [
    pkgs.bun
    pkgs.curl
    pkgs.go
    pkgs.pre-commit
    pkgs.shellcheck
  ];

  programs.jq.enable = true;

  programs.fd.enable = true;

  programs.ripgrep.enable = true;

  programs.fzf = {
    enable = true;
    defaultOptions = [
      "--height=40%"
      "--layout=reverse"
      "--border"
    ];
  };

  programs.gh = {
    enable = true;
    settings = {
      git_protocol = "ssh";
      prompt = "enabled";
      aliases = {
        co = "pr checkout";
        pv = "pr view --web";
        prc = "pr create --fill";
      };
    };
  };

  programs.awscli.enable = true;

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    silent = true;
  };

  programs.uv = {
    enable = true;
    settings = {
      python-preference = "managed";
    };
  };

  programs.yazi.enable = true;
}
