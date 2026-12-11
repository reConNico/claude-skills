#!/usr/bin/env bash
# Scan the vault, commit and push. Also usable by hand.
. "$(dirname "$0")/lib.sh"
mkdir -p "$STATE_DIR"
LOCK="$STATE_DIR/sync.lock"

mkdir "$LOCK" 2>/dev/null || { echo "$(date '+%F %T') sync already running"; exit 0; }
trap 'rmdir "$LOCK"' EXIT

cd "$VAULT" || { echo "Vault $VAULT not found"; exit 1; }
[ -d .git ] || { echo "$VAULT is not a Git repository"; exit 1; }

if [ -n "$(git status --porcelain)" ]; then
  if ! hits=$("$HOOKS_DIR/scan.sh" "$VAULT"); then
    notify "Sync stopped: possible secrets in the vault ($(printf '%s\n' "$hits" | wc -l | tr -d ' ') places). See $STATE_DIR/sync.log"
    printf '%s\n' "$hits"
    exit 1
  fi
  git add -A
  if ! git commit -q -m "vault: sync $(date '+%Y-%m-%d %H:%M')"; then
    notify "Commit failed (pre-commit scan?). See $STATE_DIR/sync.log"
    exit 1
  fi
fi

git remote get-url origin >/dev/null 2>&1 || { echo "$(date '+%F %T') committed locally, no remote configured"; exit 0; }
branch=$(git symbolic-ref --short HEAD)
if git ls-remote --exit-code --heads origin "$branch" >/dev/null 2>&1; then
  git pull --rebase -q origin "$branch" || { notify "Pull/rebase failed (conflict?). See $STATE_DIR/sync.log"; exit 1; }
fi
if git rev-parse -q --verify "origin/$branch" >/dev/null && [ -z "$(git log --oneline "origin/$branch..HEAD")" ]; then
  echo "$(date '+%F %T') up to date"
  exit 0
fi
if git push -q -u origin "$branch"; then
  echo "$(date '+%F %T') pushed"
else
  notify "Push failed. See $STATE_DIR/sync.log"
  exit 1
fi
