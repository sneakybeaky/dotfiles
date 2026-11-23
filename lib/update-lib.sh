# Shared helpers for the pin updaters (pkgs/*/update.sh and
# registry/*/update.sh). Sourced, not executed.
#
# The updaters find this file through $UPDATE_LIB, which their Nix wrappers
# (and the flake checks) set to its store path; run straight from a checkout,
# they fall back to the copy relative to themselves.
#
# Kept to bash 3.2 so the scripts also run under macOS's /bin/bash.

# update_usage: print the running script's header comment without the "# ".
# The header is the first comment block right after a shebang, which still
# holds once writeShellApplication has prepended its own preamble.
update_usage() {
  awk '
    /^#!/ { in_header = 1; next }
    in_header && /^#/ { sub(/^# ?/, ""); print; found = 1; next }
    { in_header = 0; if (found) exit }
  ' "$0"
}

# update_parse_args "$@": set check_only=true for --check, print usage and
# exit for --help, reject anything else. Callers declare check_only=false
# first, so the variable is visible in the script itself.
# shellcheck disable=SC2034 # check_only is read by the sourcing script
update_parse_args() {
  case "${1:-}" in
    --check) check_only=true ;;
    --help | -h)
      update_usage
      exit 0
      ;;
    "") ;;
    *)
      echo "update.sh: unknown argument '$1' (expected --check)" >&2
      exit 2
      ;;
  esac
}

# update_require_sources <path> <env var>: exit unless the pin file exists.
update_require_sources() {
  if [ ! -f "$1" ]; then
    echo "update.sh: no pin at '$1'" >&2
    echo "  run from the repository root, or set $2" >&2
    exit 1
  fi
}

# update_github_latest_release <owner/repo>: print the latest release's tag
# without a leading "v". GitHub's "latest" excludes drafts and prereleases.
# Set GITHUB_TOKEN to lift the 60 requests per hour anonymous rate limit.
update_github_latest_release() {
  local repo="$1" latest
  local args=(-fsSL -H "Accept: application/vnd.github+json")
  if [ -n "${GITHUB_TOKEN:-}" ]; then
    args+=(-H "Authorization: Bearer $GITHUB_TOKEN")
  fi

  latest="$(curl "${args[@]}" "https://api.github.com/repos/$repo/releases/latest" | jq -r '.tag_name')" || latest=""
  latest="${latest#v}"

  if [ -z "$latest" ] || [ "$latest" = "null" ]; then
    echo "update.sh: could not determine the latest $repo release" >&2
    return 1
  fi
  printf '%s\n' "$latest"
}

# update_prefetch_url <url>: print the SRI sha256 of the file at <url>, as
# fetchurl expects it.
update_prefetch_url() {
  nix store prefetch-file --json --hash-type sha256 "$1" | jq -r '.hash'
}

# update_require_hash <hash> <what>: finish the caller's progress line with
# the hash, or exit if the prefetch produced none.
update_require_hash() {
  if [ -z "$1" ] || [ "$1" = "null" ]; then
    echo "failed" >&2
    echo "update.sh: no hash for $2" >&2
    exit 1
  fi
  echo "$1"
}

# update_write_json <path> <json>: replace <path> atomically. The temp file
# sits next to the target so the final mv is a rename, never a copy.
update_write_json() {
  local tmp
  tmp="$(mktemp "$1.XXXXXX")"
  printf '%s\n' "$2" >"$tmp"
  mv "$tmp" "$1"
}
