# ~/.ssh/config, managed by home-manager. It replaces the hand-written file;
# the first switch moves the old one to ~/.ssh/config.backup (task apply
# passes -b backup). Add per-host blocks with programs.ssh.settings.
{
  lib,
  ...
}:
{
  programs.ssh = {
    enable = true;

    # Otherwise home-manager adds its own Host * defaults (ControlMaster,
    # HashKnownHosts, ...) and a deprecation warning.
    enableDefaultConfig = false;

    # OrbStack's `orb` host for its Linux machines. It must come before any
    # Host block, which holds for every include (home-manager writes them on
    # one line at the top). mkAfter keeps the Rex ssh guard (rex.nix) first,
    # since ssh keeps the first value it sees for each setting. ssh skips the
    # file on hosts without OrbStack.
    includes = lib.mkAfter [ "~/.orbstack/ssh/config" ];
  };

  programs.onepassword-ssh.enable = true;
}
