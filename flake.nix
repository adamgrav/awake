{
  description = "Awake: keep your Mac awake from the menu bar";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst";

    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      git-hooks,
    }:
    let
      system = "aarch64-darwin";
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      formatter.${system} = pkgs.nixfmt;

      # `nix flake check` runs the hooks; no git hooks are installed
      checks.${system}.pre-commit = git-hooks.lib.${system}.run {
        src = ./.;
        hooks = {
          end-of-file-fixer.enable = true;
          trim-trailing-whitespace.enable = true;
          nixfmt.enable = true;
          swift-format = {
            enable = true;
            name = "swift-format";
            entry = "${pkgs.swift-format}/bin/swift-format lint --strict";
            files = "\\.swift$";
          };
        };
      };

      devShells.${system}.default = pkgs.mkShell {
        packages =
          (with pkgs; [
            swift
            swiftpm
            swift-format
            apple-sdk_26
            just
            librsvg
          ])
          ++ self.checks.${system}.pre-commit.enabledPackages;
      };
    };
}
