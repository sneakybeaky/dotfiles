# .files

Inspired by [nix-starter-configs](https://github.com/Misterio77/nix-starter-configs)
and [zupo/dotfiles](https://github.com/zupo/dotfiles).

A standalone [home-manager](https://github.com/nix-community/home-manager) flake.
Shared configuration lives in `home-manager/common.nix`; per-host entrypoints
(`home-manager/home.nix`, `home-manager/work.nix`, `home-manager/tengu.nix`) add
host-specific packages and modules. Reusable modules live in
`modules/home-manager/`.

## Hosts

Each host is a `homeConfigurations` entry in `flake.nix`, keyed by
`<user>@<hostname>`:

| Configuration | Machine | System | Entrypoint |
| --- | --- | --- | --- |
| `jon@tengu` | Personal Intel Linux laptop | `x86_64-linux` | `home-manager/tengu.nix` |
| `jon@Jons-MacBook-Pro-72.local` | Personal MacBook | `aarch64-darwin` | `home-manager/home.nix` |
| `jon@Jons-M1-MacBook-Pro.local` | Personal MacBook | `aarch64-darwin` | `home-manager/home.nix` |
| `jon.barber@C4GV140CC2` | Work MacBook | `aarch64-darwin` | `home-manager/work.nix` |

To add a host, create an entrypoint that imports `./common.nix` and sets
`home.username` and `home.homeDirectory`, then add it to `flake.nix`:

```nix
"<user>@<hostname>" = mkHome "<system>" ./home-manager/<entrypoint>.nix;
```

Run `git add` on the new file, because flakes ignore untracked files.

## Install

These steps are for Linux, the default. macOS needs a few changes, listed under
[macOS](#macos).

1. Install Nix: https://determinate.systems/nix/
2. Add `trusted-users = <whoami>` to `/etc/nix/nix.custom.conf`.
3. Make sure flakes and the `nix` command are enabled. The Determinate
   installer turns them on already, but the official installer and distro
   packages don't. If `nix flake --help` fails, add this to
   `/etc/nix/nix.conf` (or `~/.config/nix/nix.conf`) and restart the Nix
   daemon (`sudo systemctl restart nix-daemon`):
   ```
   experimental-features = nix-command flakes
   ```
4. Check that `whoami` and `hostname` match a configuration in `flake.nix`
   (for example `jon@tengu`). `task build` and `task apply` pick the
   configuration from those two values.
5. Apply the configuration:
   ```shell
   nix-shell -p go-task home-manager --run "task apply"
   ```
   After the first apply, go-task and home-manager are installed, so plain
   `task apply` works.
6. If home-manager prints a one-off `sudo` command for GPU drivers during
   activation, run it. Nix-built GUI apps such as Zed and Herdr UI need it to
   find the system's graphics drivers.
7. In 1Password, turn on Settings > Developer > "Use the SSH agent", so that
   `~/.1password/agent.sock` exists. ssh uses it for every host (see
   `modules/home-manager/1password-ssh.nix`).
8. Set fish as the default shell (see below).

### Linux notes

- The Linux entrypoints run home-manager on its own on a non-NixOS distro, so
  they set `targets.genericLinux.enable = true`. This puts the Nix profile in
  the session and sets up `XDG_DATA_DIRS` and GPU drivers. Remove it if the
  machine runs NixOS.
- The Rex server runs as a systemd user service (`services.rex.enable`). It
  starts at login and stops at logout. To keep it running while you're logged
  out, run `loginctl enable-linger "$USER"` once.
- Herdr UI comes from the `herdr-gpui` flake input, not from the pinned macOS
  bundle in `pkgs/herdr-gpui`.
- Apple's `container` is only installed on macOS.

### macOS

- Steps 6 and 7 differ: there is no GPU setup step, and the 1Password SSH agent
  socket is in 1Password's group container under `~/Library`. You still need to
  turn on "Use the SSH agent".
- The Rex for Mac app runs the Rex server, so `services.rex` stays off. Install
  the app from https://www.superlogical.com/rex/docs/installation.
- Herdr UI is installed from the pinned release bundle in `pkgs/herdr-gpui`.
- The hostname that `task` uses is the output of `hostname`, which often ends in
  `.local` on macOS. Name the configuration to match.

## Set fish as the default shell

Run from your current shell (bash/zsh):

```shell
fish_path="$HOME/.nix-profile/bin/fish"
grep -qF "$fish_path" /etc/shells || echo "$fish_path" | sudo tee -a /etc/shells
chsh -s "$fish_path"
```

## Day-to-day tasks

Managed with [go-task](https://taskfile.dev); run `task` to list them.

| Task | Description |
| --- | --- |
| `task build` | Build the Nix configuration for the current host |
| `task apply` | Build and activate the configuration |
| `task update` | Update flake inputs, apply, and show what changed |
| `task update-skills` | Refresh agent skill revisions in the source registry lock |
| `task sentry-check` | Check for a newer sentry CLI release (exits 1 if one exists) |
| `task sentry-update` | Pin `pkgs/sentry` to the latest sentry CLI release |
| `task herdr-gpui-check` | Check for a newer Herdr UI release (exits 1 if one exists) |
| `task herdr-gpui-update` | Pin `pkgs/herdr-gpui` to the latest Herdr UI release |
| `task changed` | Show what changed with the last update |
| `task deps` | Show flake input versions (revisions, dates, nixpkgs release) |
| `task cache-check` | Show which packages are missing from binary caches |
| `task cache-check-unstable -- <pkg>` | Check if an unstable package is cached |

## Agent skills

Skill repositories are declared in `registry/sources/*.nix` and pinned in
`registry/sources.lock.json`. Refresh the pins with `task update-skills` (or
`nix run .#skills-sources-lock`), then review and commit the updated lock file.

## Pinned upstream binaries

`pkgs/sentry` tracks a tool that is not in nixpkgs, so its version and
per-platform hashes are pinned in `pkgs/sentry/sources.json`. Do not edit that
file by hand.

- `task sentry-check` reports whether a newer release exists, and exits 1 if so,
  which makes it usable as a CI or cron trigger.
- `task sentry-update` rewrites the pin, then runs the flake check that executes
  the new binary and asserts it reports the pinned version. Review and commit
  the updated `sources.json`.

The pin is also exposed as `passthru.updateScript`, the nixpkgs convention, so
`nix-update -F -u sentry` drives the same script.

`pkgs/herdr-gpui` works the same way (`task herdr-gpui-check`,
`task herdr-gpui-update`) and pins the signed macOS universal `Sheprd.app`
(formerly Herdr UI) from the `sheprd-labs/sheprd` GitHub release. Upstream's flake only builds Linux, so Linux hosts get
Herdr UI from the `herdr-gpui` flake input instead (see
`modules/home-manager/ai.nix`). The app's in-app updater cannot replace a copy
in the read-only Nix store; update through the pin.
