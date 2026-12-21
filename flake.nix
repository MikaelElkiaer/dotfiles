{
  description = "Unified dotfiles configuration";

  inputs = {
    # Nixpkgs
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs_master.url = "github:nixos/nixpkgs/master";

    # Darwin
    nix-darwin = {
      url = "github:LnL7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";

    # Home Manager
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # NixOS WSL
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL/main";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Others
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    dagger = {
      # WARN: Locked to this commit to avoid upgrade to v1.0.0-beta
      url = "github:dagger/nix/f01f6dd5264e96540cf0ed21c7fcc8cd743fb97d";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sofka = {
      url = "github:nklmilojevic/sofka";
      inputs.home-manager.follows = "home-manager";
      # Own (stable) nixpkgs: otherwise every nixpkgs bump forces a full Rust rebuild of an unchanged sofka
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      nix-darwin,
      nix-homebrew,
      home-manager,
      nix-index-database,
      dagger,
      sofka,
      ...
    }:
    let
      hosts = {
        "mae-mac-G00T0L7FPY" = {
          system = "aarch64-darwin";
          username = "mae";
          homeDirectory = "/Users/mae";
          isDarwin = true;
          isNixOS = false;
        };
        "twr" = {
          system = "x86_64-linux";
          username = "me";
          homeDirectory = "/home/me";
          isDarwin = false;
          isNixOS = false;
        };
        "nixos" = {
          system = "x86_64-linux";
          username = "nixos";
          homeDirectory = "/home/nixos";
          isDarwin = false;
          isNixOS = true;
        };
      };

      # Path to home-manager base directory
      hmDir = ./nix/home;

      # Names of the regular *.nix files in a directory
      nixFiles =
        dir:
        builtins.attrNames (
          nixpkgs.lib.filterAttrs (n: v: v == "regular" && nixpkgs.lib.hasSuffix ".nix" n) (
            builtins.readDir dir
          )
        );

      localPackages = map (nixpkgs.lib.removeSuffix ".nix") (nixFiles ./pkgs);

      # Every overlays/*.nix is `final: prev: { ... }`
      overlays = map (n: import (./overlays + "/${n}")) (nixFiles ./overlays);

      customPackages = nixpkgs.lib.composeManyExtensions (
        [
          (
            final: prev:
            nixpkgs.lib.genAttrs localPackages (name: prev.callPackage (./pkgs + "/${name}.nix") { })
            // {
              dagger = inputs.dagger.packages.${prev.system}.dagger;
              neovim = inputs.nixpkgs_master.legacyPackages.${prev.system}.neovim;
              sofka = inputs.sofka.packages.${prev.system}.sofka;
            }
          )
        ]
        ++ overlays
      );

      # Home Manager modules for a host: shared config plus optional hosts/<host>.nix
      hmImports =
        host:
        let
          f = hmDir + "/hosts/${host}.nix";
        in
        [
          (hmDir + "/home.nix")
          (if builtins.pathExists f then f else { })
        ];

      # Home Manager as a NixOS / nix-darwin module
      hmIntegration = host: info: {
        home-manager.backupFileExtension = "backup";
        home-manager.useGlobalPkgs = true;
        home-manager.useUserPackages = false;
        home-manager.users.${info.username}.imports = hmImports host ++ [
          nix-index-database.homeModules.nix-index
        ];
        home-manager.extraSpecialArgs = {
          inherit (info) username homeDirectory;
          inherit inputs;
        };
        nixpkgs.overlays = [ customPackages ];
      };

      # Helper for standalone Home Manager configuration
      mkHomeConfig =
        host: info:
        home-manager.lib.homeManagerConfiguration {
          pkgs = nixpkgs.legacyPackages.${info.system}.extend customPackages;
          modules = [
            {
              nixpkgs.config.allowUnfree = true;
              home.backupFileExtension = "backup";
            }
            nix-index-database.homeModules.nix-index
          ]
          ++ hmImports host
          ++ [
            {
              _module.args = {
                inherit (info) username homeDirectory;
              };
            }
          ];
        };

      # Helper for NixOS configuration (with integrated Home Manager)
      mkNixosConfig =
        host: info:
        nixpkgs.lib.nixosSystem {
          inherit (info) system;
          modules = [
            ./nix/nixos/configuration.nix
            ./nix/cachix.nix
            ./nix/gc.nix
            inputs.nixos-wsl.nixosModules.default
            home-manager.nixosModules.home-manager
            { nixpkgs.config.allowUnfree = true; }
            (hmIntegration host info)
          ];
          specialArgs = {
            inherit host info inputs;
          };
        };

      # Helper for nix-darwin configuration (with integrated Home Manager)
      mkDarwinConfig =
        host: info:
        nix-darwin.lib.darwinSystem {
          system = info.system;
          modules = [
            ./nix/darwin/configuration.nix
            ./nix/cachix.nix
            ./nix/gc.nix
            {
              nixpkgs.hostPlatform = info.system;
              nixpkgs.config.allowUnfree = true;
              system.configurationRevision = self.rev or self.dirtyRev or null;
              users.users.${info.username} = {
                name = info.username;
                home = info.homeDirectory;
              };
            }
            nix-homebrew.darwinModules.nix-homebrew
            {
              # Install and manage Homebrew itself
              nix-homebrew = {
                enable = true;
                user = info.username;
                # Take over the existing manual Homebrew installation
                autoMigrate = true;
              };
            }
            home-manager.darwinModules.home-manager
            (hmIntegration host info)
          ];
          specialArgs = {
            inherit host info inputs;
          };
        };

      systems = nixpkgs.lib.unique (map (h: h.system) (builtins.attrValues hosts));
      forAllSystems = nixpkgs.lib.genAttrs systems;
    in
    {
      # Standalone home-manager configurations
      # Usage: home-manager switch --flake .#user@host
      homeConfigurations = nixpkgs.lib.mapAttrs' (host: info: {
        name = "${info.username}@${host}";
        value = mkHomeConfig host info;
      }) hosts;

      # Darwin configurations
      # Usage: darwin-rebuild switch --flake .#host
      darwinConfigurations = nixpkgs.lib.mapAttrs (host: info: mkDarwinConfig host info) (
        nixpkgs.lib.filterAttrs (host: info: info.isDarwin) hosts
      );

      # NixOS configurations
      # Usage: nixos-rebuild switch --flake .#host
      nixosConfigurations = nixpkgs.lib.mapAttrs (host: info: mkNixosConfig host info) (
        nixpkgs.lib.filterAttrs (host: info: info.isNixOS) hosts
      );

      # Expose packages
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system}.extend customPackages;
        in
        nixpkgs.lib.genAttrs (
          [
            "dagger"
            "sofka"
          ]
          ++ localPackages
        ) (name: pkgs.${name})
      );
    };
}
