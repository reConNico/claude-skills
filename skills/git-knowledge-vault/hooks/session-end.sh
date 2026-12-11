#!/usr/bin/env bash
# Claude Code SessionEnd hook: start the sync in the background (SessionEnd has only a short time budget).
input=$(cat)
. "$(dirname "$0")/lib.sh"
cwd=$(jq -r '.cwd // ""' <<<"$input" 2>/dev/null)
vault_disabled "$cwd" && exit 0
[ -d "$VAULT/.git" ] || exit 0
mkdir -p "$STATE_DIR"
nohup "$HOOKS_DIR/sync.sh" >>"$STATE_DIR/sync.log" 2>&1 </dev/null &
exit 0
