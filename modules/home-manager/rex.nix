# Rex (https://www.superlogical.com/rex/docs/what-is-rex), from the official
# prebuilt flake (the `rex` input). This installs the `rex` CLI, the xterm-rex
# terminfo entry in ~/.terminfo, and Rex's ssh guard in ~/.ssh/config (via
# programs.ssh, see ssh.nix).
#
# On macOS the Rex for Mac app runs the server and is not in the flake; install
# it from https://www.superlogical.com/rex/docs/installation. services.rex is
# Linux-only and fails the build on Darwin, so it is left off.
#
# Update with `nix flake update rex` (task update does this too).
{
  inputs,
  ...
}:
{
  imports = [ inputs.rex.homeManagerModules.default ];

  programs.rex.enable = true;
}
