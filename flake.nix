{
  description = "matsudan's portable CLI environment (Nix flakes + home-manager)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    herdr.url = "github:ogulcancelik/herdr";

    # opencode だけ新しいバージョンに追従するための nixpkgs
    # (nixos-26.11 の opencode は古く、upstream flake は darwin で codesign が失敗する)
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  };

  outputs =
    {
      nixpkgs,
      nixpkgs-unstable,
      home-manager,
      herdr,
      ...
    }:
    let
      mkHome =
        { system, username }:
        home-manager.lib.homeManagerConfiguration {
          pkgs = import nixpkgs {
            inherit system;
            config.allowUnfree = true;
            overlays = [
              # herdr.overlays.default は rust-overlay を巻き込むので使わない
              (_final: _prev: { herdr = herdr.packages.${system}.default; })
            ];
          };
          extraSpecialArgs = {
            inherit username;
            opencodePackage = nixpkgs-unstable.legacyPackages.${system}.opencode;
            theme = import ./theme.nix;
          };
          modules = [ ./home ];
        };
    in
    {
      homeConfigurations = {
        mac = mkHome {
          system = "aarch64-darwin";
          username = "matsuda";
        };

        linux = mkHome {
          system = "x86_64-linux";
          username = "matsuda";
        };
      };
    };
}
