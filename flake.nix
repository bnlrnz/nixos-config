{
  description = "NixOS configurations for ben's machines";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";

    nixos-hardware.url = "github:NixOS/nixos-hardware";
    nixos-hardware.inputs.nixpkgs.follows = "nixpkgs";

    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    nixos-mailserver.url = "gitlab:simple-nixos-mailserver/nixos-mailserver/nixos-26.11";
    nixos-mailserver.inputs.nixpkgs.follows = "nixpkgs";

    staple-scheduler.url = "github:bnlrnz/staple-scheduler";
    staple-scheduler.inputs.nixpkgs.follows = "nixpkgs";

    # Legacy downloader script used by the Glue Specs fetch/sync role.
    spec-downloader.url = "github:bnlrnz/3GPP_Spec_Downloader";
    spec-downloader.flake = false;

    # Replacement multi-role service stack for Hub, Specs, SCAS, Stats and SA3.
    glue.url = "github:bnlrnz/3gpp_glue";
    glue.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      nixpkgs-unstable,
      sops-nix,
      ...
    }:
    let
      # Expose nixpkgs-unstable as pkgs.unstable on every host.
      unstableOverlay = final: prev: {
        unstable = import nixpkgs-unstable {
          system = final.stdenv.hostPlatform.system;
          config = prev.config;
        };
      };

      mkHost =
        host:
        nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs; };
          modules = [
            sops-nix.nixosModules.sops
            ({ ... }: {
              nixpkgs.overlays = [ unstableOverlay ];
              nix.settings.experimental-features = [
                "nix-command"
                "flakes"
              ];
            })
            ./hosts/${host}/default.nix
          ];
        };
    in
    {
      nixosConfigurations = {
        nix = mkHost "nix";
        tp-belo = mkHost "tp-belo";
        throwaway = mkHost "throwaway";
        nix-vps = mkHost "nix-vps";
        nix-pi = mkHost "nix-pi";
        nix-test = mkHost "nix-test";
      };

      formatter = {
        x86_64-linux = nixpkgs.legacyPackages.x86_64-linux.nixfmt;
        aarch64-linux = nixpkgs.legacyPackages.aarch64-linux.nixfmt;
      };
    };
}
