# This file defines overlays
# These are arbitrary named and just some conventions I use, you can name then whenever and/or make as many as you want
{ inputs, ... }:
{
  # This one brings our custom packages from the 'pkgs' directory
  additions = final: _prev: import ../pkgs final.pkgs;

  # When applied, the unstable nixpkgs set (declared in the flake inputs) will
  # be accessible through 'pkgs.unstablePkgs'
  unstable-packages = final: _prev: {
    unstablePkgs = import inputs.nixpkgs-unstable {
      system = final.stdenv.hostPlatform.system;
      config.allowUnfree = true;
      overlays = [
        # flyctl's checkPhase runs TestVersionWithoutHostname, which shells out
        # to macOS `sandbox-exec`. That syscall is blocked inside the Nix build
        # sandbox ("sandbox_apply: Operation not permitted"), so skip just that
        # test on darwin rather than disabling the whole suite.
        (_final: prev:
          if prev.stdenv.hostPlatform.isDarwin then
            {
              flyctl = prev.flyctl.overrideAttrs {
                checkFlags = [ "-skip" "TestVersionWithoutHostname" ];
              };
            }
          else
            { }
        )
      ];
    };
  };

  # Expose the numtide/llm-agents.nix package set as 'pkgs.llm-agents'.
  # Upstream removed its own overlay output, so we build the namespace from
  # the flake's per-system 'packages' instead.
  llm-agents = final: prev: {
    llm-agents = inputs.llm-agents.packages.${prev.stdenv.hostPlatform.system};
  };

  # Bump Apple's `container` past the version in nixpkgs (0.12.3 in 26.05).
  # Upstream ships a signed .pkg installer that is unpacked with xar/bsdtar,
  # so overriding `version` + `src` is enough — the build phases are unchanged.
  # Refresh `hash` with `nix-prefetch-url <url>` when bumping the version.
  container =
    let
      version = "1.1.0";
    in
    final: prev: {
      container = prev.container.overrideAttrs {
        inherit version;
        src = prev.fetchurl {
          url = "https://github.com/apple/container/releases/download/${version}/container-${version}-installer-signed.pkg";
          hash = "sha256-DKHEKiJpwlV++x2CsbOKxVPmo6PaGxF5xDm87h59ZxQ=";
        };
      };
    };
}
