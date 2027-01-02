{
  description = "Nix-on-Droid system config with home-manager.";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-on-droid = {
      #url = "github:nix-community/nix-on-droid/release-24.05";
      # to fix known issues, pin to fork hash
      # this one broke nix
      #url = "github:nix-community/nix-on-droid/prerelease-25.11";
      # this one has a PR open but not merged yet
      url = "github:taranarmo/nix-on-droid/00b13c71da452ddb650bb12194c03a18ccb26ea7";

      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    rbw.url = "github:rylos/rbw";
  };

  outputs = { self, nixpkgs, home-manager, nix-on-droid, rbw }:

    let
      system = "aarch64-linux";
      myOverlays = final: prev: {
        npm-builds = final.callPackage ./npm-builds.nix { };
      };
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ myOverlays ];
      };
    in
    {
      packages.${system} = {
        npm-builds = pkgs.npm-builds;
      };

      nixOnDroidConfigurations.default = nix-on-droid.lib.nixOnDroidConfiguration {
        inherit pkgs;
        modules = [
          ./nix-on-droid.nix
          ./common.nix
          #./termux-api.nix
        ];
        home-manager-path = home-manager.outPath;
        extraSpecialArgs = { inherit rbw; };
      };
    };
}
