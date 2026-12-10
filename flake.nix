{
  description = "Declarative macOS for the iOS build Mac (M1 Mac Studio)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    darwin.url = "github:LnL7/nix-darwin";
    darwin.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = inputs@{ self, nixpkgs, darwin, ... }:
    let
      system = "aarch64-darwin"; # Apple Silicon
      username = "alicek106"; # 단일 사용자명

      mkDarwin = hostname: darwin.lib.darwinSystem {
        inherit system;

        # 모듈 공통 인자(필요 시 사용)
        specialArgs = { inherit system username hostname inputs; };

        modules = [
          ./darwin/system.nix
          ./darwin/ios-build.nix # M1 only
        ];
      };
    in
    {
      # 키 = 호스트명 (networking.hostName 등에 그대로 들어감)
      darwinConfigurations = {
        "alicek106-m1" = mkDarwin "alicek106-m1"; # M1 Mac Studio
      };
    };
}
