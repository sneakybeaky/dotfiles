# Shared base for personal hosts (home.nix, tengu.nix). Pulls in the all-host
# common config plus the personal-only modules. Host-specific bits — username,
# home directory, genericLinux/rex — live in the entrypoints.
{ inputs, ... }:
{
  imports = [
    ./common.nix
    inputs.self.homeManagerModules.yt-dlp
    inputs.self.homeManagerModules.ai-personal
    inputs.self.homeManagerModules._1password-shell-plugins
  ];
}
