#!/usr/bin/env bash
# Detect and apply new upstream releases of the sentry CLI.
#
#   update.sh            bump sources.json to the latest release
#   update.sh --check    report only; exit 1 if a newer release exists
#
# The pin lives in sources.json rather than in default.nix so that updating is a
# JSON edit (robust) instead of a Nix-expression rewrite (fragile). That is also
# why nix-update cannot drive this package directly: it rewrites a single
# version/hash pair, and we carry one hash per platform. Hence the nixpkgs
# convention of passthru.updateScript, which points here.
#
# Releases are read from the GitHub API because that is where we fetch the
# assets from, so there is no window where a version is announced but its
# artifacts are not yet downloadable. Set GITHUB_TOKEN to lift the 60 requests
# per hour anonymous rate limit.
#
# Env:
#   SENTRY_SOURCES_JSON  pin to read/write (default: pkgs/sentry/sources.json
#                        relative to the current directory)
#   GITHUB_TOKEN         optional GitHub API token

set -euo pipefail

# shellcheck source=/dev/null
source "${UPDATE_LIB:-$(dirname "${BASH_SOURCE[0]}")/../../lib/update-lib.sh}"

check_only=false
update_parse_args "$@"

sources="${SENTRY_SOURCES_JSON:-pkgs/sentry/sources.json}"
update_require_sources "$sources" SENTRY_SOURCES_JSON

repo="$(jq -r '.repo' "$sources")"
pinned="$(jq -r '.version' "$sources")"
latest="$(update_github_latest_release "$repo")"

if [ "$latest" = "$pinned" ]; then
  echo "sentry is up to date ($pinned)"
  exit 0
fi

if [ "$check_only" = true ]; then
  echo "sentry update available: $pinned -> $latest"
  echo "  apply with: task sentry-update"
  exit 1
fi

echo "sentry: $pinned -> $latest"

# Refresh every platform hash before touching the pin, so a failed prefetch
# cannot leave behind a bumped version with stale hashes.
updated="$(jq --arg v "$latest" '.version = $v' "$sources")"

while IFS= read -r system; do
  asset="$(jq -r --arg s "$system" '.platforms[$s].asset' "$sources")"
  url="https://github.com/$repo/releases/download/$latest/$asset"

  printf '  %-16s %s ... ' "$system" "$asset"
  hash="$(update_prefetch_url "$url")"
  update_require_hash "$hash" "$url"

  updated="$(printf '%s' "$updated" | jq --arg s "$system" --arg h "$hash" \
    '.platforms[$s].hash = $h')"
done < <(jq -r '.platforms | keys[]' "$sources")

update_write_json "$sources" "$updated"

echo "updated $sources to $latest"
