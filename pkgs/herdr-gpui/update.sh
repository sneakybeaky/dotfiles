#!/usr/bin/env bash
# Detect and apply new upstream releases of Herdr UI (herdr-gpui).
#
#   update.sh            bump sources.json to the latest release
#   update.sh --check    report only; exit 1 if a newer release exists
#
# Only the macOS universal app bundle is pinned (Linux builds from the upstream
# flake), so there is a single hash. Releases are read from the GitHub API,
# whose "latest" excludes drafts and prereleases. Set GITHUB_TOKEN to lift the
# 60 requests per hour anonymous rate limit.
#
# Env:
#   HERDR_GPUI_SOURCES_JSON  pin to read/write (default:
#                            pkgs/herdr-gpui/sources.json relative to the
#                            current directory)
#   GITHUB_TOKEN             optional GitHub API token

set -euo pipefail

# shellcheck source=/dev/null
source "${UPDATE_LIB:-$(dirname "${BASH_SOURCE[0]}")/../../lib/update-lib.sh}"

check_only=false
update_parse_args "$@"

sources="${HERDR_GPUI_SOURCES_JSON:-pkgs/herdr-gpui/sources.json}"
update_require_sources "$sources" HERDR_GPUI_SOURCES_JSON

repo="$(jq -r '.repo' "$sources")"
pinned="$(jq -r '.version' "$sources")"
latest="$(update_github_latest_release "$repo")"

if [ "$latest" = "$pinned" ]; then
  echo "herdr-gpui is up to date ($pinned)"
  exit 0
fi

if [ "$check_only" = true ]; then
  echo "herdr-gpui update available: $pinned -> $latest"
  echo "  apply with: task herdr-gpui-update"
  exit 1
fi

echo "herdr-gpui: $pinned -> $latest"

# Must match the asset and tag naming in default.nix.
asset="sheprd-$latest-macos-universal.app.tar.gz"
url="https://github.com/$repo/releases/download/v$latest/$asset"

printf '  %s ... ' "$asset"
hash="$(update_prefetch_url "$url")"
update_require_hash "$hash" "$url"

# Write version and hash together, so a failed prefetch above can never leave a
# bumped version with a stale hash.
updated="$(jq --arg v "$latest" --arg h "$hash" '.version = $v | .hash = $h' "$sources")"
update_write_json "$sources" "$updated"

echo "updated $sources to $latest"
