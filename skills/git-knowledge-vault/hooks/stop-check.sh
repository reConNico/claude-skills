#!/usr/bin/env bash
# Claude Code Stop hook: after substantial work (then at most every INTERVAL seconds)
# ask Claude once to write new project knowledge into the vault.
input=$(cat)
. "$(dirname "$0")/lib.sh"
INTERVAL="${CLAUDE_VAULT_INTERVAL:-1200}"   # seconds between two checks
MIN_LINES="${CLAUDE_VAULT_MIN_LINES:-40}"   # new transcript lines before a check makes sense

command -v jq >/dev/null 2>&1 || exit 0
[ -d "$NOTES" ] || exit 0
[ "$(jq -r '.stop_hook_active // false' <<<"$input")" = "true" ] && exit 0
cwd=$(jq -r '.cwd // ""' <<<"$input")
vault_disabled "$cwd" && exit 0

sid=$(jq -r '.session_id // "unknown"' <<<"$input" | tr -cd 'A-Za-z0-9_-')
transcript=$(jq -r '.transcript_path // ""' <<<"$input")
mkdir -p "$STATE_DIR"
state="$STATE_DIR/${sid:-unknown}"
now=$(date +%s)
lines=0
[ -f "$transcript" ] && lines=$(wc -l <"$transcript" | tr -d ' ')
last_ts=0; last_lines=0
[ -f "$state" ] && read -r last_ts last_lines <"$state"

# The vault was just updated: reset the timer, do not interrupt.
if [ -n "$(find "$NOTES" -type f -name '*.md' -mmin -10 -not -path '*/.obsidian/*' -not -path '*/.git/*' 2>/dev/null | head -1)" ]; then
  echo "$now $lines" >"$state"
  exit 0
fi

[ $((now - last_ts)) -lt "$INTERVAL" ] && exit 0
[ $((lines - last_lines)) -lt "$MIN_LINES" ] && exit 0
echo "$now $lines" >"$state"

reason="Vault check (skill git-knowledge-vault): Has new project knowledge come up since the last check (decisions, status, architecture, open questions, next steps)? If yes: update it in the vault under $NOTES/projects/<project>/ (status.md, decisions.md, session log, _index.md) and follow the security rules: no passwords, keys, tokens or credentials. If no, or the session belongs to no project: write nothing and end without further comment."
jq -n --arg r "$reason" '{decision: "block", reason: $r}'
exit 0
