#!/usr/bin/env bash
# scripts/worktree.sh
# Create, list, inspect, and remove isolated Git worktrees under .worktrees/.
# SPDX-License-Identifier: GPL-3.0-or-later

set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  ./scripts/worktree.sh create <task-name> [branch-name] [base-ref]
  ./scripts/worktree.sh list
  ./scripts/worktree.sh status <task-name>
  ./scripts/worktree.sh remove <task-name> [--force]
  ./scripts/worktree.sh help

Rules:
  - <task-name> must match ^[a-z0-9][a-z0-9._-]{0,63}$ (no '..', '/', or '\').
  - [branch-name] must be a valid Git branch name and must not start with '-'.
  - [base-ref] must not start with '-' and must resolve to an existing commit.
  - Worktrees live under .worktrees/<task-name>.
  - Defaults: branch=task/<task-name>, base-ref=HEAD.
EOF
}

die() {
  printf '[ERROR] %s\n' "$1" >&2
  exit 1
}

require_git_repo() {
  command -v git >/dev/null 2>&1 || die "git is not installed or not in PATH."
  local script_dir parent_dir
  script_dir="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
  parent_dir="$(CDPATH='' cd -- "$script_dir/.." && pwd)"
  REPO_ROOT="$(git -C "$parent_dir" rev-parse --show-toplevel 2>/dev/null)" || die "Not inside a Git repository."
  WORKTREE_BASE="$REPO_ROOT/.worktrees"
}

validate_task_name() {
  local name="$1"
  [[ -n "$name" ]] || die "Task name must not be empty."

  case "$name" in
    *..*|*/*|*\\*)
      die "Invalid task name '$name': path separators and '..' are forbidden."
      ;;
  esac

  if [[ ! "$name" =~ ^[a-z0-9][a-z0-9._-]{0,63}$ ]]; then
    die "Invalid task name '$name'. Allowed: [a-z0-9][a-z0-9._-]{0,63}."
  fi
}

validate_branch_name() {
  local branch="$1"
  [[ -n "$branch" ]] || die "Branch name must not be empty."
  [[ "$branch" != -* ]] || die "Invalid branch name '$branch': must not start with '-'."
  [[ "$branch" != *..* ]] || die "Invalid branch name '$branch': '..' is forbidden."
  if [[ "$branch" =~ [[:space:]] ]]; then
    die "Invalid branch name '$branch': whitespace is forbidden."
  fi
  if ! git check-ref-format --branch "$branch" >/dev/null 2>&1; then
    die "Invalid Git branch name '$branch'."
  fi
}

validate_base_ref() {
  local ref="$1"
  [[ -n "$ref" ]] || die "Base ref must not be empty."
  [[ "$ref" != -* ]] || die "Invalid base ref '$ref': must not start with '-'."
  if [[ "$ref" =~ [[:space:]] ]]; then
    die "Invalid base ref '$ref': whitespace is forbidden."
  fi
  git -C "$REPO_ROOT" rev-parse --verify --end-of-options "${ref}^{commit}" >/dev/null 2>&1 || die "Base ref '$ref' does not resolve to a commit."
}

cmd_create() {
  [[ "$#" -ge 1 && "$#" -le 3 ]] || die "Usage: ./scripts/worktree.sh create <task-name> [branch-name] [base-ref]"
  validate_task_name "$1"

  local task_name="$1"
  local branch_name="${2:-task/$task_name}"
  local base_ref="${3:-HEAD}"
  local target_dir="$WORKTREE_BASE/$task_name"

  validate_branch_name "$branch_name"
  validate_base_ref "$base_ref"
  [[ ! -e "$target_dir" ]] || die "Target path already exists: $target_dir"

  mkdir -p "$WORKTREE_BASE"

  if git -C "$REPO_ROOT" show-ref --verify --quiet "refs/heads/$branch_name"; then
    git -C "$REPO_ROOT" worktree add -- "$target_dir" "$branch_name"
  else
    git -C "$REPO_ROOT" worktree add -b "$branch_name" -- "$target_dir" "$base_ref"
  fi

  printf '[OK] Worktree created:\n     Path:   %s\n     Branch: %s\n' "$target_dir" "$branch_name"
}

cmd_list() {
  git -C "$REPO_ROOT" worktree list
}

cmd_status() {
  [[ "$#" -eq 1 ]] || die "Usage: ./scripts/worktree.sh status <task-name>"
  validate_task_name "$1"
  local target_dir="$WORKTREE_BASE/$1"
  [[ -d "$target_dir" ]] || die "Worktree not found: $target_dir"
  git -C "$target_dir" status --short --branch
}

cmd_remove() {
  [[ "$#" -ge 1 && "$#" -le 2 ]] || die "Usage: ./scripts/worktree.sh remove <task-name> [--force]"
  validate_task_name "$1"

  local task_name="$1"
  local force_flag="${2:-}"
  if [[ -n "$force_flag" && "$force_flag" != "--force" ]]; then
    die "Unknown remove option '$force_flag'. Allowed: --force."
  fi

  local target_dir="$WORKTREE_BASE/$task_name"
  [[ -d "$target_dir" ]] || die "Worktree not found: $target_dir"

  local dirty
  dirty="$(git -C "$target_dir" status --porcelain)"
  if [[ -n "$dirty" && "$force_flag" != "--force" ]]; then
    die "Worktree '$target_dir' has uncommitted changes. Commit first or pass --force after approval."
  fi

  if [[ "$force_flag" == "--force" ]]; then
    git -C "$REPO_ROOT" worktree remove --force -- "$target_dir"
  else
    git -C "$REPO_ROOT" worktree remove -- "$target_dir"
  fi

  git -C "$REPO_ROOT" worktree prune
  printf '[OK] Worktree removed and pruned: %s\n' "$target_dir"
}

main() {
  [[ "$#" -ge 1 ]] || { usage; exit 1; }
  local action="$1"
  shift

  case "$action" in
    help|-h|--help)
      usage
      exit 0
      ;;
  esac

  require_git_repo

  case "$action" in
    create|add)      cmd_create "$@" ;;
    list|ls)         cmd_list ;;
    status)          cmd_status "$@" ;;
    remove|rm|clean) cmd_remove "$@" ;;
    *)
      usage >&2
      die "Unknown command: '$action'"
      ;;
  esac
}

main "$@"
