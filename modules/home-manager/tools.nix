{
  inputs,
  lib,
  pkgs,
  ...
}:
{

  home.packages =
    with pkgs;
    # Apple's container runtime is macOS-only.
    lib.optionals stdenv.hostPlatform.isDarwin [ container ]
    ++ [
      gnumake
      dig
      unrar
      wget
      unstablePkgs._1password-cli
      unstablePkgs.asciinema
      unstablePkgs.axel
      unstablePkgs.devenv
      unstablePkgs.devbox
      unstablePkgs.duf
      unstablePkgs.gdb
      unstablePkgs.get_iplayer
      unstablePkgs.glow
      unstablePkgs.go-task
      unstablePkgs.hydra-check
      unstablePkgs.jq
      unstablePkgs.lnav
      unstablePkgs.mkcert
      unstablePkgs.ncdu
      unstablePkgs.ngrok
      unstablePkgs.ripgrep
      unstablePkgs.tldr
      # From the dagger/nix flake input; tracks upstream releases directly.
      inputs.dagger.packages.${pkgs.stdenv.hostPlatform.system}.dagger
    ];

}
