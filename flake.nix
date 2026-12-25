{
  description = "dd's NixOS machines";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { nixpkgs, disko, ... }:
    let
      mkHost = name: nixpkgs.lib.nixosSystem {
        modules = [
          disko.nixosModules.disko
          { networking.hostName = name; }
          ./hosts/${name}
          ./modules/base.nix
          ./modules/disk.nix
          ./modules/desktop.nix
          ./modules/software.nix
        ];
      };
    in {
      nixosConfigurations = nixpkgs.lib.genAttrs [ "desktop" "t430" "qemu" ] mkHost;
    };
}
