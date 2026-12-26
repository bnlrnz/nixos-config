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

    # Plain source tree (no flake.nix) for the SCAS Browser Flask app.
    # Bump with `nix flake update scas_browser` to deploy the latest main.
    scas_browser.url = "github:bnlrnz/scas_browser/main";
    scas_browser.flake = false;

    spec-butler.url = "github:bnlrnz/3gpp_spec_butler";
    spec-butler.inputs.nixpkgs.follows = "nixpkgs";

    spec-downloader.url = "github:bnlrnz/3GPP_Spec_Downloader";
    spec-downloader.flake = false;

    scas-doc-processor.url = "github:bnlrnz/scas_doc_processor";
    scas-doc-processor.inputs.nixpkgs.follows = "nixpkgs";

    sa3-document-manager.url = "github:bnlrnz/sa3_document_manager";
    sa3-document-manager.inputs.nixpkgs.follows = "nixpkgs";

    hub.url = "github:bnlrnz/3gpp_hub";
    hub.inputs.nixpkgs.follows = "nixpkgs";

    # Public code only; the login-gated portal cache is fetched on the
    # host (see modules/services/3gpp_hub.nix, gpp-stats-fetch).
    stats.url = "github:bnlrnz/3gpp_stats";
    stats.inputs.nixpkgs.follows = "nixpkgs";

    # Replacement multi-role service stack (Phase 8 cutover, staged first as
    # parallel-run services with separate state/runtime dirs).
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
