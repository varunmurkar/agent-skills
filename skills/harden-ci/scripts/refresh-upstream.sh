#!/usr/bin/env bash
set -euo pipefail

url=https://github.com/ChiefGyk3D/git-your-ship-together.git
cache="${XDG_CACHE_HOME:-$HOME/.cache}/agent-skills/git-your-ship-together.git"
latest=refs/heads/latest
reviewed=refs/heads/reviewed

if [[ $# == 2 && $1 == --reviewed ]]; then
  if [[ "$2" != "$(git -C "$cache" rev-parse --verify "$latest")" ]]; then
    printf 'Cache changed; review the current revision first.\n' >&2
    exit 1
  fi
  printf 'verify %s %s\nupdate %s %s\n' "$latest" "$2" "$reviewed" "$2" |
    git -C "$cache" update-ref --stdin
  exit
fi
if [[ $# != 0 ]]; then
  printf 'Usage: %s [--reviewed SHA]\n' "$0" >&2
  exit 2
fi

mkdir -p "$cache"
if [[ ! -f "$cache/HEAD" ]]; then
  git init --bare --quiet "$cache"
fi
current=$(git -C "$cache" rev-parse --verify "$latest" 2>/dev/null || true)
if remote=$(GIT_TERMINAL_PROMPT=0 git ls-remote --exit-code "$url" HEAD) &&
  { [[ "${remote%%$'\t'*}" == "$current" ]] ||
    GIT_TERMINAL_PROMPT=0 git -C "$cache" fetch --quiet --depth=1 --no-tags "$url" "+HEAD:$latest"; }; then
  status=current
else
  status=stale
fi

head=$(git -C "$cache" rev-parse --verify "$latest" 2>/dev/null) || {
  printf 'Upstream unavailable; no cached revision.\n' >&2
  exit 1
}
printf 'cache=%s\nhead=%s\nstatus=%s\n' "$cache" "$head" "$status"
if base=$(git -C "$cache" rev-parse --verify "$reviewed" 2>/dev/null); then
  printf 'reviewed=%s\n' "$base"
  git -C "$cache" diff --name-status "$base" "$head"
fi
