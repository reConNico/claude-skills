#!/usr/bin/env bash
# Initial vault inventory for many projects, one after another via headless Claude Code.
#
#   vault-init-all.sh                 every folder in $PROJECTS_DIR (default ~/projects)
#   vault-init-all.sh app-a app-b     only these folders (names or paths)
#   vault-init-all.sh --dry-run       only show what would happen
#
# Logs: ~/.cache/git-knowledge-vault/init/<slug>.log
. "$(cd "$(dirname "$0")/../hooks" && pwd)/lib.sh"
PROJECTS_DIR="${PROJECTS_DIR:-$HOME/projects}"
MAX_TURNS="${VAULT_INIT_MAX_TURNS:-40}"
LOG_DIR="$STATE_DIR/init"
CMD_FILE="$SKILL_DIR/commands/vault-init.md"

DRY=0
[ "${1:-}" = "--dry-run" ] && { DRY=1; shift; }

command -v claude >/dev/null || { echo "claude (Claude Code CLI) not found."; exit 1; }
[ -f "$CMD_FILE" ] || { echo "$CMD_FILE missing."; exit 1; }
[ -d "$NOTES" ] || { echo "Notes folder $NOTES missing. Run install.sh first."; exit 1; }
mkdir -p "$LOG_DIR"

targets=()
if [ $# -gt 0 ]; then
  for a in "$@"; do
    if [ -d "$a" ]; then targets+=("$(cd "$a" && pwd)"); else targets+=("$PROJECTS_DIR/$a"); fi
  done
else
  for d in "$PROJECTS_DIR"/*/; do
    d="${d%/}"
    [ "$d" -ef "$VAULT" ] && continue
    targets+=("$d")
  done
fi

# Build the prompt from the slash command (drop frontmatter, replace $ARGUMENTS).
prompt_for() {
  awk 'BEGIN{fm=0} /^---$/ && fm<2 {fm++; next} fm>=2' "$CMD_FILE" \
    | sed -e "s|\$ARGUMENTS|$1|g" -e "s|<skill>|$SKILL_DIR|g" -e "s|<notes>|$NOTES|g"
}

echo "Vault: $NOTES"
echo "Projects: ${#targets[@]}"
[ $DRY -eq 0 ] && git -C "$VAULT" pull --rebase --autostash -q 2>/dev/null

ok=0; fail=0
for d in "${targets[@]}"; do
  slug="$(basename "$d")"
  if [ ! -d "$d" ]; then echo "✗ $slug: folder not found"; fail=$((fail+1)); continue; fi
  if [ $DRY -eq 1 ]; then echo "• $slug  ($d)"; continue; fi

  echo "▶ $slug …"
  if (cd "$d" && CLAUDE_VAULT_DISABLE=1 claude -p "$(prompt_for "$slug")" \
        --add-dir "$VAULT" \
        --permission-mode acceptEdits \
        --max-turns "$MAX_TURNS" \
        --allowedTools "Read" "Glob" "Grep" "Write" "Edit" "MultiEdit" \
          "Bash(git log:*)" "Bash(git remote -v)" "Bash(git branch:*)" "Bash(ls:*)" \
          "Bash($HOOKS_DIR/scan.sh:*)" \
        --disallowedTools "Read(**/.env)" "Read(**/.env.local)" "Read(**/.env.*.local)" \
          "Read(**/auth.json)" "Read(**/*.pem)" "Read(**/*.key)" "Read(**/*.sql)" "Read(**/*.sql.gz)" \
     ) >"$LOG_DIR/$slug.log" 2>&1; then
    echo "  ✓ done"; tail -6 "$LOG_DIR/$slug.log" | sed 's/^/    /'
    ok=$((ok+1))
  else
    echo "  ✗ failed, see $LOG_DIR/$slug.log"; fail=$((fail+1))
  fi
done

[ $DRY -eq 1 ] && exit 0
echo
echo "Done: $ok ok, $fail failed."
echo "Secret scan + commit + push …"
"$HOOKS_DIR/sync.sh"
