#!/usr/bin/env bash
# Installer for the git-knowledge-vault skill (Claude Code).
#
#   Personal vault:     curl -fsSL https://raw.githubusercontent.com/reConNico/claude-skills/main/skills/git-knowledge-vault/install.sh | bash
#   Shared team vault:  curl -fsSL .../install.sh | bash -s -- --remote git@github.com:your-org/knowledge-vault.git
#
# Options (pass after "bash -s --"):
#   --vault PATH    local path of the vault (default ~/knowledge-vault, or the path of a previous install)
#   --remote URL    Git remote of a shared vault: cloned if the vault does not exist yet,
#                   added as origin if the existing vault has none
#   --notes DIR     subfolder of the vault that holds the notes (default: the vault root, "." resets it)
#   --no-hooks      install skill and /vault-init only, no Claude Code hooks and no Git pre-commit hook
#   --uninstall     remove skill, hooks and /vault-init (the vault itself is left untouched)
#
# Environment:
#   CLAUDE_HOME       default ~/.claude
#   SKILLS_REF        git ref to install from, default "main"
#   SKILLS_BASE_URL   override the download location (e.g. a fork, or file:// for testing)
set -euo pipefail

SKILL="git-knowledge-vault"
REF="${SKILLS_REF:-main}"
BASE="${SKILLS_BASE_URL:-https://raw.githubusercontent.com/reConNico/claude-skills/$REF/skills/$SKILL}"
CLAUDE_HOME="${CLAUDE_HOME:-$HOME/.claude}"
TARGET="$CLAUDE_HOME/skills/$SKILL"
SETTINGS="$CLAUDE_HOME/settings.json"
CMD_DST="$CLAUDE_HOME/commands/vault-init.md"
MARKER="installed by $SKILL"
FILES="SKILL.md README.md
hooks/lib.sh hooks/session-start.sh hooks/stop-check.sh hooks/pre-write-scan.sh hooks/session-end.sh
hooks/sync.sh hooks/scan.sh hooks/secret-patterns.txt hooks/git-hooks/pre-commit
commands/vault-init.md tools/vault-init-all.sh
templates/_index.md templates/gitignore
templates/project/README.md templates/project/status.md templates/project/decisions.md
templates/project/architecture.md templates/project/open-questions.md"

VAULT_ARG=""; REMOTE=""; NOTES_ARG=""; NOTES_SET=0; WITH_HOOKS=1; UNINSTALL=0
while [ $# -gt 0 ]; do
  case "$1" in
    --vault)     VAULT_ARG="${2:?--vault needs a path}"; shift 2 ;;
    --remote)    REMOTE="${2:?--remote needs a URL}"; shift 2 ;;
    --notes)     NOTES_ARG="${2:?--notes needs a folder name}"; NOTES_SET=1; shift 2 ;;
    --no-hooks)  WITH_HOOKS=0; shift ;;
    --uninstall) UNINSTALL=1; shift ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

command -v git >/dev/null || { echo "git is required." >&2; exit 1; }
command -v curl >/dev/null || { echo "curl is required." >&2; exit 1; }
if [ "$WITH_HOOKS" = 1 ] || [ "$UNINSTALL" = 1 ]; then
  command -v jq >/dev/null || { echo "jq is required for the hooks (macOS: brew install jq, Debian/Ubuntu: apt install jq), or pass --no-hooks." >&2; exit 1; }
fi

expand_path() {
  case "$1" in
    "~") printf '%s\n' "$HOME" ;;
    "~/"*) printf '%s\n' "$HOME/${1#\~/}" ;;
    /*) printf '%s\n' "${1%/}" ;;
    *) printf '%s\n' "$PWD/${1%/}" ;;
  esac
}

# Values of a previous install (config.env), ignoring the current environment.
PREV_VAULT=""; PREV_NOTES=""
if [ -f "$TARGET/config.env" ]; then
  { read -r PREV_VAULT; read -r PREV_NOTES; } < <(env -u CLAUDE_VAULT -u CLAUDE_VAULT_NOTES \
    bash -c '. "$1" >/dev/null 2>&1; printf "%s\n%s\n" "${CLAUDE_VAULT:-}" "${CLAUDE_VAULT_NOTES:-}"' _ "$TARGET/config.env") || true
fi

# Edits settings.json (with a timestamped backup). $1 = install|uninstall
edit_settings() {
  mkdir -p "$CLAUDE_HOME"
  [ -f "$SETTINGS" ] || echo '{}' >"$SETTINGS"
  cp "$SETTINGS" "$SETTINGS.bak.$(date +%Y%m%d%H%M%S)"
  local new='{}'
  if [ "$1" = install ]; then
    new=$(jq -n --arg d "$TARGET/hooks" '
      def cmd($f; $t): {type: "command", command: ("\"" + $d + "/" + $f + "\""), timeout: $t};
      {
        SessionStart: [{hooks: [cmd("session-start.sh"; 20)]}],
        Stop:         [{hooks: [cmd("stop-check.sh"; 10)]}],
        PreToolUse:   [{matcher: "Write|Edit|MultiEdit", hooks: [cmd("pre-write-scan.sh"; 10)]}],
        SessionEnd:   [{hooks: [cmd("session-end.sh"; 10)]}]
      }')
  fi
  # Remove earlier entries of this skill (idempotent), then append. Other hooks stay untouched.
  jq --argjson new "$new" --arg mark "/skills/$SKILL/hooks/" '
    .hooks = (.hooks // {})
    | .hooks |= with_entries(.value |= map(select((.hooks // []) | all((.command // "") | contains($mark) | not))))
    | reduce ($new | to_entries[]) as $e (.; .hooks[$e.key] = ((.hooks[$e.key] // []) + $e.value))
    | .hooks |= with_entries(select(.value | length > 0))
    | if (.hooks | length) == 0 then del(.hooks) else . end
  ' "$SETTINGS" >"$SETTINGS.tmp" && mv "$SETTINGS.tmp" "$SETTINGS"
}

if [ "$UNINSTALL" = 1 ]; then
  [ -f "$SETTINGS" ] && edit_settings uninstall && echo "✓ Removed the hooks from $SETTINGS (backup next to it)"
  if [ -n "$PREV_VAULT" ] && [ "$(git -C "$PREV_VAULT" config --local --get core.hooksPath 2>/dev/null || true)" = "$TARGET/hooks/git-hooks" ]; then
    git -C "$PREV_VAULT" config --local --unset core.hooksPath
    echo "✓ Removed the pre-commit scan from $PREV_VAULT"
  fi
  if grep -qs "$MARKER" "$CMD_DST"; then rm -f "$CMD_DST"; echo "✓ Removed /vault-init"; fi
  [ -n "$CLAUDE_HOME" ] && rm -rf "$TARGET"
  echo "Removed $SKILL. The vault itself was left untouched${PREV_VAULT:+ ($PREV_VAULT)}."
  exit 0
fi

# 1. Download the skill
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
for f in $FILES; do
  mkdir -p "$TMP/$(dirname "$f")"
  curl -fsSL "$BASE/$f" -o "$TMP/$f"
done
mkdir -p "$TARGET"
cp -R "$TMP/." "$TARGET/"
chmod +x "$TARGET"/hooks/*.sh "$TARGET/hooks/git-hooks/pre-commit" "$TARGET/tools/vault-init-all.sh"
echo "✓ Installed the skill to $TARGET"

# 2. Vault: use, clone or create
VAULT="$(expand_path "${VAULT_ARG:-${PREV_VAULT:-$HOME/knowledge-vault}}")"
if [ "$NOTES_SET" = 1 ]; then NOTES_REL="$NOTES_ARG"; else NOTES_REL="$PREV_NOTES"; fi
NOTES_REL="${NOTES_REL#./}"; NOTES_REL="${NOTES_REL%/}"; [ "$NOTES_REL" = "." ] && NOTES_REL=""

if [ -d "$VAULT/.git" ]; then
  echo "✓ Using the existing vault $VAULT"
  if [ -n "$REMOTE" ]; then
    current="$(git -C "$VAULT" remote get-url origin 2>/dev/null || true)"
    if [ -z "$current" ]; then
      git -C "$VAULT" remote add origin "$REMOTE"; echo "✓ Added $REMOTE as origin"
    elif [ "$current" != "$REMOTE" ]; then
      echo "! The vault already has a different origin ($current), left unchanged"
    fi
  fi
elif [ -n "$REMOTE" ]; then
  if [ -e "$VAULT" ] && [ -n "$(ls -A "$VAULT" 2>/dev/null)" ]; then
    echo "$VAULT exists, is not empty and is not a Git repository. Pick another --vault." >&2; exit 1
  fi
  git clone -q "$REMOTE" "$VAULT"
  echo "✓ Cloned the shared vault to $VAULT"
else
  mkdir -p "$VAULT"
  git -C "$VAULT" init -q
  echo "✓ Created a new vault in $VAULT (add a remote later with --remote to share it)"
fi
git -C "$VAULT" rev-parse -q --verify HEAD >/dev/null || git -C "$VAULT" symbolic-ref HEAD refs/heads/main

# 3. Scaffold the notes, only if the vault has no index yet (never touch an existing structure)
NOTES_DIR="$VAULT${NOTES_REL:+/$NOTES_REL}"
if [ ! -f "$NOTES_DIR/_index.md" ]; then
  today="$(date +%F)"
  mkdir -p "$NOTES_DIR/projects" "$NOTES_DIR/_templates"
  touch "$NOTES_DIR/projects/.gitkeep"
  sed "s/{{date}}/$today/" "$TARGET/templates/_index.md" >"$NOTES_DIR/_index.md"
  if [ ! -d "$NOTES_DIR/_templates/project" ]; then
    cp -R "$TARGET/templates/project" "$NOTES_DIR/_templates/"
    mkdir -p "$NOTES_DIR/_templates/project/sessions"
    touch "$NOTES_DIR/_templates/project/sessions/.gitkeep"
  fi
  [ -f "$VAULT/.gitignore" ] || cp "$TARGET/templates/gitignore" "$VAULT/.gitignore"
  echo "✓ Created _index.md, projects/ and _templates/project/ in $NOTES_DIR"
fi

cat >"$TARGET/config.env" <<EOF
# git-knowledge-vault settings, written by install.sh. Environment variables with the same name win.
: "\${CLAUDE_VAULT:=$VAULT}"
: "\${CLAUDE_VAULT_NOTES:=$NOTES_REL}"
EOF

# 4. Hooks
if [ "$WITH_HOOKS" = 1 ]; then
  previous="$(git -C "$VAULT" config --local --get core.hooksPath 2>/dev/null || true)"
  if [ -n "$previous" ] && [ "$previous" != "$TARGET/hooks/git-hooks" ]; then
    echo "! Replacing core.hooksPath of the vault (was: $previous)"
  fi
  git -C "$VAULT" config core.hooksPath "$TARGET/hooks/git-hooks"
  echo "✓ Git pre-commit secret scan active in the vault"
  edit_settings install
  echo "✓ Registered the Claude Code hooks in $SETTINGS (backup next to it)"
  command -v gitleaks >/dev/null || echo "  Optional: install gitleaks for a second, more thorough commit scan."
elif [ -f "$SETTINGS" ] && command -v jq >/dev/null; then
  edit_settings uninstall
fi

# 5. Slash command /vault-init
mkdir -p "$CLAUDE_HOME/commands"
if [ -e "$CMD_DST" ] || [ -L "$CMD_DST" ]; then
  if ! grep -qs "$MARKER" "$CMD_DST"; then
    mv "$CMD_DST" "$CMD_DST.bak.$(date +%Y%m%d%H%M%S)"
    echo "! Moved your existing /vault-init command aside (.bak)"
  fi
  rm -f "$CMD_DST"
fi
cp "$TARGET/commands/vault-init.md" "$CMD_DST"
echo "✓ Slash command /vault-init installed"

# 6. Remote check
if git -C "$VAULT" remote get-url origin >/dev/null 2>&1; then
  if GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=5" git -C "$VAULT" ls-remote -q origin >/dev/null 2>&1; then
    echo "✓ The remote is reachable without a prompt (needed for the background sync)"
  else
    echo "! The remote is not reachable without a prompt. Load your SSH key into the agent (macOS: ssh-add --apple-use-keychain ~/.ssh/<key>) or use a credential helper."
  fi
fi

cat <<MSG

Done. Active from the next Claude Code session.

  Vault:  $VAULT
  Notes:  $NOTES_DIR
  Sync:   $TARGET/hooks/sync.sh  (runs automatically at session end, log in ~/.cache/$SKILL/sync.log)

Next steps:
  - Open $NOTES_DIR as a vault in Obsidian (optional).
  - Run /vault-init inside a project to capture it, or $TARGET/tools/vault-init-all.sh for many projects at once.
  - Sharing with a team: push the vault to a PRIVATE Git repository, then every teammate runs this installer with --remote <url>.
  - Opt out per project with a .no-vault file in the project folder, everywhere with CLAUDE_VAULT_DISABLE=1.
MSG
