# Points ssh at the 1Password SSH agent for every host.
#
# Neither home-manager nor the 1Password shell-plugins flake configures this,
# so it is done here. The socket paths are fixed by 1Password: on macOS it
# lives in the app's group container (2BUA8C4S2C is 1Password's team ID), on
# Linux under ~/.1password. Enable "Use the SSH agent" in 1Password's
# Developer settings for the socket to exist.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.onepassword-ssh;
in
{
  options.programs.onepassword-ssh = {
    enable = lib.mkEnableOption "the 1Password SSH agent as ssh's IdentityAgent";

    socket = lib.mkOption {
      type = lib.types.str;
      default =
        if pkgs.stdenv.hostPlatform.isDarwin then
          "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
        else
          "~/.1password/agent.sock";
      defaultText = lib.literalMD "1Password's agent socket for the host platform";
      description = "Path of the 1Password SSH agent socket.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.programs.ssh.enable;
        message = "programs.onepassword-ssh needs programs.ssh.enable = true, because only that writes ~/.ssh/config.";
      }
    ];

    # home-manager does not quote values, and the macOS path has a space.
    programs.ssh.settings."*".IdentityAgent = ''"${cfg.socket}"'';
  };
}
