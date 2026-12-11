#!/usr/bin/env bash
# Claude Code PreToolUse hook (Write|Edit|MultiEdit):
# blocks every write into the vault that looks like a secret, BEFORE it reaches the disk.
input=$(cat)
. "$(dirname "$0")/lib.sh"
command -v jq >/dev/null 2>&1 || exit 0

file=$(jq -r '.tool_input.file_path // ""' <<<"$input")
vault_real=$(cd "$VAULT" 2>/dev/null && pwd -P)
case "$file" in
  "$VAULT"/*) ;;
  "${vault_real:-/nonexistent}"/*) ;;
  *) exit 0 ;;
esac

content=$(jq -r '[.tool_input.content, .tool_input.new_string, (.tool_input.edits // [] | .[].new_string)] | map(select(. != null)) | join("\n")' <<<"$input")
hits=$(printf '%s\n' "$content" | "$HOOKS_DIR/scan.sh" --stdin "new-content")
rc=$?
if [ $rc -ne 0 ]; then
  {
    if [ $rc -eq 1 ]; then
      echo "BLOCKED by the secret scan: the content for $file looks like credentials (lines in the new content):"
      echo "$hits"
    else
      echo "BLOCKED: the secret scan could not run (exit $rc), so the write into the vault was stopped."
    fi
    echo "Replace real values with [REDACTED: <kind>] or a reference (e.g. 'password manager -> entry XY', variable name without value) and write again."
  } >&2
  exit 2
fi
exit 0
