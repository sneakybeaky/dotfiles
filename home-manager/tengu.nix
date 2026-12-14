# tengu: personal Intel (x86_64) Linux laptop home-manager configuration.
# Shared config lives in ./common.nix.
{
  inputs,
  pkgs,
  ...
}:
{
  imports = [
    ./common.nix
    inputs.self.homeManagerModules.yt-dlp
    inputs.self.homeManagerModules.ai-personal
    inputs.self.homeManagerModules._1password-shell-plugins
  ];

  home = {
    username = "jon";
    homeDirectory = "/home/jon";
  };

  # Standalone home-manager on a non-NixOS distro: sets up XDG_DATA_DIRS,
  # the Nix profile in the session, and GPU drivers for Nix-built GUI apps
  # (Zed, Herdr UI). Remove this if tengu runs NixOS.
  targets.genericLinux.enable = true;

  # On Linux the Rex server runs as a systemd user service (on macOS the Rex
  # app runs it instead; see modules/home-manager/rex.nix).
  services.rex.enable = true;

  home.packages = with pkgs; [
    unstablePkgs.go-task
  ];
}
