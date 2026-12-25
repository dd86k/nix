{
  description = "dd's NixOS machines";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";
  };

  # Keep disko, it lets NixOS understand `disko.devices`, used in
  # `modules/disk.nix` and `disko.packages.${system}.disko`.
  outputs = { nixpkgs, disko, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      mkHost = name: nixpkgs.lib.nixosSystem {
        modules = [
          disko.nixosModules.disko
          { networking.hostName = name; }
          ./configs/${name}
          ./modules/base.nix
          ./modules/disk.nix
          ./modules/desktop.nix
          ./modules/software.nix
        ];
      };
    in {
      nixosConfigurations = nixpkgs.lib.genAttrs [ "desktop" "t430" "qemu" ] mkHost;

      # Installer, for "nix run" from the live ISO
      packages.${system}.default = pkgs.writeShellApplication {
        name = "installer";
        runtimeInputs = [ pkgs.git disko.packages.${system}.disko ];
        text = builtins.readFile ./install.sh;
      };
    };
}
