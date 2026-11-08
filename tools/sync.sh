#!/usr/bin/env bash
# Deterministic half of an upstream sync. The procedure lives in the cataclysm-sync
# skill; this script is what `just sync-*` calls.
#
#   ./tools/sync.sh fetch            fetch upstream, print branch/base/tip/count
#   ./tools/sync.sh start            create or reuse today's sync branch, switch to it
#   ./tools/sync.sh merge            merge upstream/master (conflicts stay in the tree)
#   ./tools/sync.sh find <ref>       PR number, PR URL or sha -> upstream commit(s)
#   ./tools/sync.sh revert <sha> [mainline]
#                                    revert one commit (a merge needs its mainline, usually 1),
#                                    abort on conflict (exit 1)
set -euo pipefail

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

need_clean_tree() {
  if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
    echo "error: the working tree has uncommitted changes; commit or stash them first" >&2
    git status --short --untracked-files=no >&2
    exit 1
  fi
}

cmd_fetch() {
  git fetch --no-tags upstream master
  printf 'branch:   %s\n' "$(git rev-parse --abbrev-ref HEAD)"
  printf 'base:     %s\n' "$(git merge-base HEAD upstream/master)"
  printf 'upstream: %s\n' "$(git rev-parse upstream/master)"
  printf 'commits:  %s\n' "$(git rev-list --count HEAD..upstream/master)"
}

cmd_start() {
  need_clean_tree
  branch="sync/upstream-$(date +%Y-%m-%d)"
  if git rev-parse --verify --quiet "refs/heads/$branch" >/dev/null; then
    git switch "$branch" >/dev/null
  else
    git switch -c "$branch" >/dev/null
  fi
  printf 'on %s at %s\n' "$(git rev-parse --abbrev-ref HEAD)" "$(git log -1 --format=%h)"
}

cmd_merge() {
  need_clean_tree
  git merge --no-edit upstream/master
}

cmd_find() {
  ref=${1:?usage: sync.sh find <pr-number|pr-url|sha>}
  case "$ref" in
    *github.com*/pull/*) ref=$(printf '%s' "$ref" | sed 's#.*/pull/##; s#[/?].*##') ;;
    '#'*) ref=${ref#\#} ;;
  esac
  if printf '%s' "$ref" | grep -qE '^[0-9a-f]{7,40}$'; then
    git log -1 --format='%H %ad %s' --date=short "$ref"
  elif printf '%s' "$ref" | grep -qE '^[0-9]+$'; then
    git log --format='%H %ad %s' --date=short upstream/master --grep="#$ref" | head -5
  else
    git log --format='%H %ad %s' --date=short upstream/master --grep="$ref" | head -5
  fi
}

cmd_revert() {
  sha=${1:?usage: sync.sh revert <sha> [mainline]}
  mainline=${2:-}
  if [ -n "$mainline" ]; then
    if git revert --no-edit -m "$mainline" "$sha"; then
      return 0
    fi
  elif git revert --no-edit "$sha"; then
    return 0
  fi
  printf '\nREVERT CONFLICT: %s\n' "$sha" >&2
  printf 'conflicting paths:\n' >&2
  git diff --name-only --diff-filter=U >&2
  git revert --abort
  printf 'revert aborted; the tree is clean again\n' >&2
  exit 1
}

case "${1:-}" in
  fetch) cmd_fetch ;;
  start) cmd_start ;;
  merge) cmd_merge ;;
  find) shift; cmd_find "$@" ;;
  revert) shift; cmd_revert "$@" ;;
  *) echo "usage: sync.sh {fetch|start|merge|find <ref>|revert <sha> [mainline]}" >&2; exit 2 ;;
esac
