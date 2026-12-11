#!/usr/bin/env bash
# Claude Code SessionStart hook: pull the vault and point Claude at it.
input=$(cat)
. "$(dirname "$0")/lib.sh"
cwd=$(jq -r '.cwd // ""' <<<"$input" 2>/dev/null)
vault_disabled "$cwd" && exit 0
[ -d "$VAULT/.git" ] || exit 0

note=""
if git -C "$VAULT" remote get-url origin >/dev/null 2>&1; then
  branch=$(git -C "$VAULT" symbolic-ref --short HEAD 2>/dev/null)
  git -C "$VAULT" ls-remote --exit-code --heads origin "$branch" >/dev/null 2>&1
  rc=$?
  if [ $rc -eq 0 ]; then
    git -C "$VAULT" pull --rebase --autostash -q origin "$branch" >/dev/null 2>&1 || \
      note=" (Note: git pull in the vault failed, possibly a conflict. Tell the user before writing.)"
  elif [ $rc -ne 2 ]; then
    note=" (Note: the vault remote is not reachable: offline or SSH key not loaded. Notes may be outdated.)"
  fi
fi

cat <<EOF
Knowledge vault: $NOTES (project list: _index.md).$note
If this session belongs to a project, use the skill git-knowledge-vault: load the project context from the vault and keep it up to date there. Never write passwords, keys, tokens or credentials into the vault.
EOF
exit 0
