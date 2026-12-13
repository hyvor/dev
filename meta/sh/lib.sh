#!/bin/bash
# Shared helpers for ./run and ./wk. Source this file, do not execute it.

DEV_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORKTREES_DIR="$DEV_DIR/worktrees"
COMPONENTS="talk blogs post relay internal core"
GITHUB_ORG="https://github.com/hyvor"

die() {
  echo "Error: $*" >&2
  exit 1
}

is_component() {
  local c
  for c in $COMPONENTS; do
    [ "$c" = "$1" ] && return 0
  done
  return 1
}

require_component() {
  is_component "$1" || die "Unknown component '$1'. Supported: $COMPONENTS"
}

# Clone hyvor/<repo> into ./<repo> if it is not available locally.
ensure_repo() {
  local repo=$1
  if [ ! -d "$DEV_DIR/$repo" ]; then
    echo "$repo is not available locally. Cloning $GITHUB_ORG/$repo ..."
    git clone "$GITHUB_ORG/$repo" "$DEV_DIR/$repo" || die "Could not clone $GITHUB_ORG/$repo"
  fi
}

# Directory of a worktree: ./worktrees/<worktree>
worktree_dir() {
  echo "$WORKTREES_DIR/$1"
}

# Worktree names must start with the component name (post -> post2, post-fix)
check_worktree_name() {
  local component=$1 worktree=$2
  case "$worktree" in
    "$component"*) ;;
    *) die "Worktree name '$worktree' must start with the component name '$component' (ex: ${component}2, ${component}-my-feature)" ;;
  esac
  [[ "$worktree" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "Worktree name '$worktree' may only contain a-z, 0-9 and '-' (it is used in hostnames)"
}

# Lists the worktree names of a component (only those inside ./worktrees)
list_worktrees() {
  local component=$1 path
  git -C "$DEV_DIR/$component" worktree list --porcelain 2>/dev/null |
    sed -n 's/^worktree //p' |
    while read -r path; do
      case "$path" in
        "$WORKTREES_DIR"/*) basename "$path" ;;
      esac
    done
}

# Idempotently create a user and database (plus _testing and _e2e variants) in the shared Postgres
ensure_database() {
  local db=$1 name
  for name in "$db" "${db}_testing" "${db}_e2e"; do
    docker exec hyvor-service-pgsql psql -U postgres -tAc "SELECT 1 FROM pg_roles WHERE rolname='$name'" | grep -q 1 ||
      docker exec hyvor-service-pgsql psql -U postgres -v ON_ERROR_STOP=1 -qc "CREATE USER $name" ||
      die "Could not create Postgres user $name. Is ./services running?"
    docker exec hyvor-service-pgsql psql -U postgres -tAc "SELECT 1 FROM pg_database WHERE datname='$name'" | grep -q 1 ||
      docker exec hyvor-service-pgsql psql -U postgres -v ON_ERROR_STOP=1 -qc "CREATE DATABASE $name" -c "GRANT ALL PRIVILEGES ON DATABASE $name TO $name"
  done
}
