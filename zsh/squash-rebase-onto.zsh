#!/usr/bin/env zsh
#
# squash-rebase-onto
#
# Rebases a target branch onto a fresh single-commit "squash" snapshot of a
# source branch, replacing whatever squash snapshot it was previously based
# on. Built for pulling in a fast-moving/rebasing dependency branch (e.g. a
# shared "data mapper" branch) without cluttering the target branch's history
# with the source branch's individual commits.
#
# Example (netliq chart data mapper -> net liq chart branch):
#   squash-rebase-onto \
#     --source ATP-15969-android-netliq-chart-data-mapper \
#     --target ATP-15892-android-net-liq-chart \
#     --base main \
#     --message "ATP-15969 android netliq chart data mapper"
#
# Re-run the exact same command any time the source branch gets new commits,
# even if its own history was rewritten (rebased onto main/another branch) —
# it tags the previous squash point so the next run can find and drop it
# cleanly before laying down the new one.

squash-rebase-onto() {
  emulate -L zsh
  setopt local_options pipefail

  local source_branch=""
  local target_branch=""
  local base_branch="main"
  local message=""
  local remote="origin"
  local snapshot_branch=""
  local tag_name=""
  local dry_run=false
  local assume_yes=false

  local usage="
Usage: squash-rebase-onto --source <branch> [--target <branch>] [--base <branch>]
                           [--message <msg>] [--remote <name>]
                           [--snapshot-branch <name>] [--tag <name>]
                           [--dry-run] [--yes]

  --source          Branch to squash (the fast-moving dependency branch). Required.
  --target          Branch to rebase onto the squash. Defaults to the current branch.
  --base            Branch --source forked from (e.g. main or ATP-15883-...).
                     Defaults to 'main'. Used to compute what belongs to --source.
  --message         Commit message for the squash commit (' - squashed' is appended).
                     Defaults to --source's branch name.
  --remote          Git remote to fetch from. Defaults to 'origin'.
  --snapshot-branch Name for the local one-commit snapshot branch.
                     Defaults to 'squashed-<source>'.
  --tag             Name of the tag used to remember the previous squash point,
                     so the next run can find and drop it.
                     Defaults to 'squash-base--<source>--<target>'.
  --dry-run         Print the git commands instead of running them.
  --yes, -y         Skip the confirmation prompt before rebasing.
"

  while (( $# > 0 )); do
    case "$1" in
      --source) source_branch="$2"; shift 2 ;;
      --target) target_branch="$2"; shift 2 ;;
      --base) base_branch="$2"; shift 2 ;;
      --message) message="$2"; shift 2 ;;
      --remote) remote="$2"; shift 2 ;;
      --snapshot-branch) snapshot_branch="$2"; shift 2 ;;
      --tag) tag_name="$2"; shift 2 ;;
      --dry-run) dry_run=true; shift ;;
      --yes|-y) assume_yes=true; shift ;;
      -h|--help) print -r -- "$usage"; return 0 ;;
      *) print -u2 -- "Unknown argument: $1"; print -r -- "$usage"; return 1 ;;
    esac
  done

  if [[ -z "$source_branch" ]]; then
    print -u2 -- "Missing required --source <branch>."
    print -r -- "$usage"
    return 1
  fi

  if ! git rev-parse --is-inside-work-tree &>/dev/null; then
    print -u2 -- "Not inside a git repository."
    return 1
  fi

  : ${target_branch:=$(git branch --show-current)}
  : ${message:=$source_branch}
  : ${snapshot_branch:="squashed-${source_branch}"}
  : ${tag_name:="squash-base--${source_branch}--${target_branch}"}

  if [[ -z "$target_branch" ]]; then
    print -u2 -- "Could not determine --target (detached HEAD?). Pass it explicitly."
    return 1
  fi

  if [[ -n "$(git status --porcelain)" ]]; then
    print -u2 -- "Working tree isn't clean — commit or stash before running this."
    return 1
  fi

  run() {
    if $dry_run; then
      print -r -- "[dry-run] $*"
      return 0
    fi
    "$@"
  }

  print -r -- "==> Fetching ${source_branch} and ${base_branch} from ${remote}"
  run git fetch "$remote" "$source_branch" "$base_branch" || return 1

  print -r -- "==> Rebuilding snapshot branch: ${snapshot_branch}"
  run git checkout -B "$snapshot_branch" "${remote}/${source_branch}" || return 1

  if $dry_run; then
    print -r -- "[dry-run] merge_base=\$(git merge-base HEAD ${remote}/${base_branch})"
    print -r -- "[dry-run] git reset --soft \$merge_base"
    print -r -- "[dry-run] git commit -m \"${message} - squashed\"  # only if there's a diff to squash"
  else
    local merge_base
    merge_base=$(git merge-base HEAD "${remote}/${base_branch}") || return 1
    git reset --soft "$merge_base" || return 1
    if git diff --cached --quiet; then
      print -r -- "Nothing to squash — ${source_branch} matches ${base_branch}."
    else
      git commit -m "${message} - squashed" || return 1
    fi
  fi

  print -r -- "==> Checking out target branch: ${target_branch}"
  run git checkout "$target_branch" || return 1

  local old_base
  if git rev-parse -q --verify "refs/tags/${tag_name}" &>/dev/null; then
    old_base=$(git rev-parse "refs/tags/${tag_name}")
    print -r -- "==> Found previous squash-base tag '${tag_name}' -> ${old_base:0:8}"
  else
    old_base=$(git merge-base "$target_branch" "${remote}/${base_branch}")
    print -r -- "==> No previous squash-base tag found (first run) — using merge-base with ${base_branch} -> ${old_base:0:8}"
  fi

  print -r -- "==> This will rebase ${target_branch} onto ${snapshot_branch}, dropping/replacing everything after ${old_base:0:8}."
  if ! $dry_run && ! $assume_yes; then
    print -n -- "Continue? [y/N] "
    read -r reply
    if [[ "$reply" != [yY] ]]; then
      print -r -- "Aborted."
      return 1
    fi
  fi

  run git rebase --onto "$snapshot_branch" "$old_base" "$target_branch" || return 1

  print -r -- "==> Tagging new squash base for next time: ${tag_name}"
  run git tag -f "$tag_name" "$snapshot_branch" || return 1

  print -r -- "Done. ${target_branch} is now rebased onto the latest squash of ${source_branch}."
}
