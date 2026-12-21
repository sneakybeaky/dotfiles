# Personal MacBook home-manager configuration.
# Shared config lives in ./common.nix.
{
  inputs,
  pkgs,
  ...
}:
{
  imports = [ ./personal.nix ];

  home = {
    username = "jon";
    homeDirectory = "/Users/jon";
  };
}
