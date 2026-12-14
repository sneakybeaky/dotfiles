{
  description = "Your new nix config";

  nixConfig = {
    extra-substituters = [
      "https://cache.numtide.com"
      "https://nix-community.cachix.org"
    ];
    extra-trusted-public-keys = [
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    ];
  };

  inputs = {
    # Nixpkgs
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";
    # You can access packages and modules from different nixpkgs revs
    # at the same time. Here's an working example:
    # nixpkgs-unstable (not nixos-unstable): it is gated on Darwin builds, so it
    # fits these macOS home-manager hosts and usually picks up fixes sooner.
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    # Also see the 'unstable-packages' overlay at 'overlays/default.nix'.

    # Home manager
    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # LLM Agents
    llm-agents.url = "github:numtide/llm-agents.nix";

    # 1Password Shell Plugins (home-manager module)
    _1password-shell-plugins.url = "github:1Password/shell-plugins";
    _1password-shell-plugins.inputs.nixpkgs.follows = "nixpkgs";

    # Dagger CLI (official NUR repo, updated by Dagger's release pipeline)
    dagger.url = "github:dagger/nix";
    dagger.inputs.nixpkgs.follows = "nixpkgs";

    # Herdr UI. Upstream's flake only builds Linux, so it is used on Linux hosts
    # only; macOS installs the release bundle from pkgs/herdr-gpui instead.
    # Upstream tracks unstable, so follow ours rather than stable.
    herdr-gpui.url = "github:penso/herdr-gpui";
    herdr-gpui.inputs.nixpkgs.follows = "nixpkgs-unstable";

    # Rex terminal multiplexer (official prebuilt flake, stable channel). The
    # channel URL serves the newest release; flake.lock pins the exact one.
    # Upstream tracks unstable, so follow ours rather than stable.
    rex.url = "https://pkgs.superlogical.com/rex/nix/stable.tar.gz";
    rex.inputs.nixpkgs.follows = "nixpkgs-unstable";

    # mise from upstream's own flake, pinned to a release tag (bump the tag to
    # upgrade). nixpkgs lags upstream releases, and newer releases carry the
    # GitHub release-attestation fixes. Built from source: no binary cache.
    mise.url = "github:jdx/mise/v2026.12.6";
    mise.inputs.nixpkgs.follows = "nixpkgs-unstable";

    # Agent Skills
    # Skill repositories are managed via the source registry
    # (registry/sources/*.nix + registry/sources.lock.json) rather than as
    # flake inputs. Refresh them with `nix run .#skills-sources-lock`.
    agent-skills.url = "github:Kyure-A/agent-skills-nix";
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      ...
    }@inputs:
    let
      inherit (nixpkgs) lib;

      # Supported systems for your flake packages, shell, etc.
      systems = [
        "aarch64-linux"
        "i686-linux"
        "x86_64-linux"
        "aarch64-darwin"
        "x86_64-darwin"
      ];
      # This is a function that generates an attribute by calling a function you
      # pass to it, with each system as an argument
      forAllSystems = lib.genAttrs systems;

      # An instantiated nixpkgs with unfree allowed. 'nixpkgs.config' from
      # modules/home-manager/nixpkgs.nix cannot apply to an already-built pkgs
      # set (only overlays can be appended after the fact), so the config has to
      # be set here instead. pkgs/sentry is FSL-1.1, which nixpkgs treats as
      # unfree, and would otherwise refuse to build.
      pkgsFor =
        system:
        import nixpkgs {
          inherit system;
          config.allowUnfree = true;
        };

      claudePluginsFor = pkgs: pkgs.callPackage ./registry/claude-plugins { };

    in
    {
      # Your custom packages
      # Accessible through 'nix build', 'nix shell', etc
      packages = forAllSystems (system: import ./pkgs (pkgsFor system));
      # Formatter for your nix files, available through 'nix fmt'
      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt);

      apps = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
          agentLib = inputs.agent-skills.lib.agent-skills;
          sourceLockProgram = agentLib.mkSourceLockProgram {
            inherit pkgs;
            # npins >= 0.5 is required to emit the v8 source lock schema that
            # agent-skills-nix consumes; nixpkgs 26.05 still ships 0.4.x.
            npins = inputs.nixpkgs-unstable.legacyPackages.${system}.npins;
          };

          # A '<name>-check' / '<name>-update' pair around one update script,
          # so both share one source of truth for "what is the latest
          # release". The check app only reports, exiting 1 when the pin is
          # behind.
          mkUpdateApps = name: updateScript: {
            "${name}-check" = {
              type = "app";
              program = "${pkgs.writeShellScript "${name}-check" ''
                exec ${updateScript} --check
              ''}";
            };
            "${name}-update" = {
              type = "app";
              program = updateScript;
            };
          };
        in
        {
          # Refresh the agent-skills source registry lock via
          # 'nix run .#skills-sources-lock'.
          skills-sources-lock = {
            type = "app";
            program = "${sourceLockProgram}/bin/skills-sources-lock";
          };
        }
        // mkUpdateApps "sentry" self.packages.${system}.sentry.updateScript
        # The pinned Herdr UI macOS release.
        // mkUpdateApps "herdr-gpui" self.packages.${system}.herdr-gpui.updateScript
        # Moves the Claude Code plugins pinned in
        # registry/claude-plugins/sources.json to their branch heads.
        // mkUpdateApps "claude-plugins" (claudePluginsFor pkgs).updateScript
      );

      # Sandboxed checks, run via 'nix flake check'.
      checks = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;

          # Runs a no-network shell test suite. The suite is copied to the
          # store on its own, so the updaters it drives can't reach
          # lib/update-lib.sh by relative path; hand it over explicitly.
          mkScriptTest =
            name: script:
            pkgs.runCommand "${name}-test"
              {
                nativeBuildInputs = [
                  pkgs.bash
                  pkgs.jq
                  pkgs.coreutils
                  pkgs.gnugrep
                ];
                UPDATE_LIB = ./lib/update-lib.sh;
              }
              ''
                bash ${script}
                touch "$out"
              '';

          # Asserts that 'getVersion', run with the package on PATH and a
          # writable HOME, prints the version the derivation pins. 'extraCheck'
          # runs afterwards.
          mkVersionCheck =
            name:
            {
              package,
              getVersion,
              extraInputs ? [ ],
              extraCheck ? "",
            }:
            pkgs.runCommand "${name}-version-test"
              {
                nativeBuildInputs = [ package ] ++ extraInputs;
              }
              ''
                export HOME="$(mktemp -d)"
                got="$(${getVersion})"
                want="${package.version}"
                if [ "$got" != "$want" ]; then
                  echo "${name} has the wrong version" >&2
                  echo "  want: $want" >&2
                  echo "  got:  $got" >&2
                  exit 1
                fi
                ${extraCheck}
                touch "$out"
              '';
        in
        {
          # Acceptance tests for the nono pack reconcile logic.
          nono-reconcile = mkScriptTest "nono-reconcile" "${./modules/home-manager/nono}/tests/reconcile_test.sh";

          # Acceptance tests for the pin updaters.
          sentry-update = mkScriptTest "sentry-update" "${./pkgs/sentry}/tests/update_test.sh";
          herdr-gpui-update = mkScriptTest "herdr-gpui-update" "${./pkgs/herdr-gpui}/tests/update_test.sh";
          claude-plugins-update = mkScriptTest "claude-plugins-update" "${./registry/claude-plugins}/tests/update_test.sh";

          # The tests above run update.sh straight from the source tree, so
          # also build the wrapped scripts (writeShellApplication shellchecks
          # each one) and lint the library they source, which those checks
          # skip.
          update-scripts =
            pkgs.runCommand "update-scripts-test" { nativeBuildInputs = [ pkgs.shellcheck ]; }
              ''
                shellcheck --shell=bash ${./lib/update-lib.sh}
                : ${self.packages.${system}.sentry.updateScript}
                : ${self.packages.${system}.herdr-gpui.updateScript}
                : ${(claudePluginsFor pkgs).updateScript}
                touch "$out"
              '';

          # The packaged sentry CLI must actually run on this system.
          sentry = mkVersionCheck "sentry" {
            package = self.packages.${system}.sentry;
            getVersion = "sentry --version";
          };
        }
        # The pinned macOS bundle must be the release the derivation claims, and
        # its executable must start from the wrapper (--help exits without
        # launching the GUI).
        // lib.optionalAttrs (lib.hasSuffix "-darwin" system) {
          herdr-gpui =
            let
              herdr-gpui = self.packages.${system}.herdr-gpui;
            in
            mkVersionCheck "herdr-gpui" {
              package = herdr-gpui;
              extraInputs = [ pkgs.gnugrep ];
              getVersion = "grep -A1 CFBundleShortVersionString ${herdr-gpui}/Applications/Sheprd.app/Contents/Info.plist | grep -o '[0-9][0-9.]*'";
              extraCheck = "herdr-gpui --help >/dev/null";
            };
        }
      );

      # Your custom packages and modifications, exported as overlays
      overlays = import ./overlays { inherit inputs; };
      # Reusable home-manager modules you might want to export
      # These are usually stuff you would upstream into home-manager
      homeManagerModules = import ./modules/home-manager;

      # Standalone home-manager configuration entrypoint
      # Available through 'home-manager --flake .#your-username@your-hostname'
      homeConfigurations =
        let

          # Build a standalone home-manager configuration for a host of the
          # given system from a single entrypoint module.
          mkHome =
            system: module:
            home-manager.lib.homeManagerConfiguration {
              # Home-manager requires 'pkgs' instance
              pkgs = pkgsFor system;
              extraSpecialArgs = {
                inherit inputs;
              };
              modules = [ module ];
            };

        in
        {
          "jon@Jons-MacBook-Pro-72.local" = mkHome "aarch64-darwin" ./home-manager/home.nix;
          "jon@Jons-M1-MacBook-Pro.local" = mkHome "aarch64-darwin" ./home-manager/home.nix;
          "jon.barber@C4GV140CC2" = mkHome "aarch64-darwin" ./home-manager/work.nix;
          "jon@tengu" = mkHome "x86_64-linux" ./home-manager/tengu.nix;
        };
    };
}
