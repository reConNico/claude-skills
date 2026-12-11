# Shared settings for the git-knowledge-vault hooks. Sourced, not executed.
# config.env (written by install.sh) sets defaults; environment variables with the same name win.
SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOKS_DIR="$SKILL_DIR/hooks"
# shellcheck disable=SC1091
[ -f "$SKILL_DIR/config.env" ] && . "$SKILL_DIR/config.env"

VAULT="${CLAUDE_VAULT:-$HOME/knowledge-vault}"
VAULT="${VAULT%/}"
NOTES="$VAULT${CLAUDE_VAULT_NOTES:+/${CLAUDE_VAULT_NOTES%/}}"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/git-knowledge-vault"

# Non-interactive Git: never hang on a password or passphrase prompt inside a hook.
export GIT_TERMINAL_PROMPT=0
export GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh -o BatchMode=yes -o ConnectTimeout=8}"

vault_disabled() {
  [ "${CLAUDE_VAULT_DISABLE:-0}" = "1" ] && return 0
  # Per project opt-out: a .no-vault file in the working directory.
  [ -n "${1:-}" ] && [ -f "$1/.no-vault" ] && return 0
  return 1
}

notify() {
  echo "$(date '+%F %T') $1"
  if command -v osascript >/dev/null 2>&1; then
    osascript -e "display notification \"$1\" with title \"Knowledge vault\"" >/dev/null 2>&1
  elif command -v notify-send >/dev/null 2>&1; then
    notify-send "Knowledge vault" "$1" >/dev/null 2>&1
  fi
  return 0
}
