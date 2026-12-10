# macos-nix

Mac Studio 밀어버릴 때 손으로 해야 하는 초기 세팅들:

- `xcode-select --install`
- nix 설치: `curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install`
- build (최초 1회): `sudo nix run github:LnL7/nix-darwin#darwin-rebuild -- switch --flake .#"<호스트>"`
  - `<호스트>`: M1 Mac Studio = `alicek106-m1`
  - 이후에는 `./apply.sh` (현재 LocalHostName으로 설정 선택)
