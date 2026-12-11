#!/usr/bin/env bash
# Secret scan for the knowledge vault.
# Prints only "file:line" for hits (never the content) and exits 1. Exit 3 = scan could not run.
#
#   scan.sh <file|folder>...   scan files or folders
#   scan.sh --stdin [label]    scan text from stdin
#   scan.sh --staged           scan staged files (for pre-commit)
#
# Patterns: secret-patterns.txt next to this file, plus .vault-secret-patterns at the vault root
# (team-wide extras, one extended regex per line, no empty lines).
. "$(dirname "$0")/lib.sh"
PATTERNS="$HOOKS_DIR/secret-patterns.txt"
[ -f "$PATTERNS" ] || { echo "scan.sh: $PATTERNS missing" >&2; exit 3; }
PATTERN_ARGS=(-f "$PATTERNS")
[ -s "$VAULT/.vault-secret-patterns" ] && PATTERN_ARGS+=(-f "$VAULT/.vault-secret-patterns")

# Lines that only point to where a secret lives, or are already redacted, are fine.
ALLOW='\[REDACTED|<SECRET>|<[A-Z_]{3,}>|password manager|passwortmanager|1password|bitwarden|keepass|keychain'

filter() {
  # input "label:line:content" -> output "label:line" for real hits
  grep -viE "$ALLOW" | cut -d: -f1-2
}

case "${1:-}" in
  --stdin)
    label="${2:-input}"
    hits=$(grep -nIEi "${PATTERN_ARGS[@]}" | awk -v p="$label" '{print p ":" $0}' | filter)
    ;;
  --staged)
    hits=$(git diff --cached --name-only -z --diff-filter=ACM | while IFS= read -r -d '' f; do
      git show ":$f" 2>/dev/null | grep -nIEi "${PATTERN_ARGS[@]}" | awk -v p="$f" '{print p ":" $0}' | filter
    done)
    ;;
  ""|-*)
    echo "Usage: scan.sh <path>... | --stdin [label] | --staged" >&2
    exit 3
    ;;
  *)
    hits=$(grep -rHnIEi "${PATTERN_ARGS[@]}" \
      --exclude-dir=.git --exclude-dir=.obsidian --exclude-dir=.trash \
      --exclude=.vault-secret-patterns "$@" 2>/dev/null | filter)
    ;;
esac

hits=$(printf '%s\n' "$hits" | sed '/^$/d')
if [ -n "$hits" ]; then
  printf '%s\n' "$hits"
  exit 1
fi
exit 0
