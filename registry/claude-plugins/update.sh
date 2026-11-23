#!/usr/bin/env bash
# Move every pinned Claude Code plugin to the head of its tracked branch.
#
#   update.sh            bump sources.json to the latest commits
#   update.sh --check    report only; exit 1 if any plugin is behind
#
# Branch heads are read with `git ls-remote`, which needs no GitHub API token
# and is not rate limited. Hashes come from `nix flake prefetch`, whose NAR
# hash is exactly what fetchFromGitHub expects.
#
# Every new hash is computed before anything is written, so a failed fetch
# cannot leave behind a bumped rev with a stale hash.
#
# Env:
#   CLAUDE_PLUGINS_SOURCES_JSON  pin to read/write (default:
#                                registry/claude-plugins/sources.json relative
#                                to the current directory)

set -euo pipefail

# shellcheck source=/dev/null
source "${UPDATE_LIB:-$(dirname "${BASH_SOURCE[0]}")/../../lib/update-lib.sh}"

check_only=false
update_parse_args "$@"

sources="${CLAUDE_PLUGINS_SOURCES_JSON:-registry/claude-plugins/sources.json}"
update_require_sources "$sources" CLAUDE_PLUGINS_SOURCES_JSON

updated="$(cat "$sources")"
behind=0

while IFS= read -r name; do
  owner="$(jq -r --arg n "$name" '.[$n].owner' "$sources")"
  repo="$(jq -r --arg n "$name" '.[$n].repo' "$sources")"
  branch="$(jq -r --arg n "$name" '.[$n].branch' "$sources")"
  pinned="$(jq -r --arg n "$name" '.[$n].rev' "$sources")"

  latest="$(git ls-remote "https://github.com/$owner/$repo.git" "refs/heads/$branch" | cut -f1)"

  if [ -z "$latest" ]; then
    echo "update.sh: could not read $owner/$repo branch '$branch'" >&2
    exit 1
  fi

  if [ "$latest" = "$pinned" ]; then
    echo "$name is up to date (${pinned:0:7})"
    continue
  fi

  behind=$((behind + 1))

  if [ "$check_only" = true ]; then
    echo "$name update available: ${pinned:0:7} -> ${latest:0:7}"
    continue
  fi

  printf '%s: %s -> %s ... ' "$name" "${pinned:0:7}" "${latest:0:7}"
  hash="$(
    nix --extra-experimental-features 'nix-command flakes' \
      flake prefetch --json "github:$owner/$repo/$latest" | jq -r '.hash'
  )"
  update_require_hash "$hash" "github:$owner/$repo/$latest"

  updated="$(printf '%s' "$updated" | jq --arg n "$name" --arg r "$latest" --arg h "$hash" \
    '.[$n].rev = $r | .[$n].hash = $h')"
done < <(jq -r 'keys[]' "$sources")

if [ "$check_only" = true ]; then
  if [ "$behind" -gt 0 ]; then
    echo "  apply with: task claude-plugins-update"
    exit 1
  fi
  exit 0
fi

if [ "$behind" -eq 0 ]; then
  exit 0
fi

update_write_json "$sources" "$updated"

echo "updated $sources"
