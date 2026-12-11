# git-knowledge-vault

Claude Code skill that gives every project a shared, always current memory: a folder of Markdown notes in a **Git repository** that the whole team (and every Claude session) reads and writes. Open it in [Obsidian](https://obsidian.md) and you get a browsable team wiki that maintains itself.

No more "where were we?" at the start of a session, no knowledge stuck in one person's chat history, and **no credentials in the docs**, enforced by three layers of secret scanning.

## How it works

1. **Session start:** a hook pulls the vault. Claude finds the project's folder, reads status, open questions, recent decisions and the last session logs, and tells you the current state in 2 to 4 lines.
2. **While working:** Claude writes new knowledge right away: decisions into an append-only log, setup and commands into `architecture.md`, the current state into `status.md`. A Stop hook nudges it after substantial work (at most every 20 minutes) if it forgot.
3. **Session end:** Claude writes a short session log. A hook scans the vault, commits and pushes in the background. Your teammates get it with their next session.

```
_index.md                    # all projects, one line each
_templates/project/          # template for new projects
projects/
  <project-slug>/
    README.md                # goal, client, stack, links, where credentials live
    status.md                # current state, next steps, blockers
    decisions.md             # decision log, append only
    architecture.md          # stack, setup, commands, integrations
    open-questions.md
    sessions/YYYY-MM-DD-short-title.md
```

## Secret protection

Project docs are exactly where API keys and admin passwords tend to leak. This skill stops them at three points:

| Layer | When | What happens |
|---|---|---|
| Skill rules | Always | Claude stores only references ("password manager → entry X", variable names without values) and redacts secrets it sees |
| PreToolUse hook | Before every Write/Edit into the vault | Content that looks like a secret is blocked before it reaches the disk |
| Git pre-commit hook | Every commit (Claude, sync, Obsidian Git plugin, manual) | Commits with secrets are rejected, plus [gitleaks](https://github.com/gitleaks/gitleaks) if installed |

Hits are reported as `file:line` only, never with the value. Patterns live in `hooks/secret-patterns.txt`; add team-wide extras in a `.vault-secret-patterns` file at the vault root (one extended regex per line).

## Requirements

- [Claude Code](https://docs.claude.com/en/docs/claude-code/overview) (the hooks run in the CLI and the desktop app)
- `git`, `curl`, `jq` (macOS: `brew install jq`)
- For sharing: a **private** Git repository and non-interactive access to it (SSH key in the agent, or a credential helper)
- Optional: `gitleaks` for a second commit scan, Obsidian to browse the notes

## Install

Personal vault in `~/knowledge-vault`:

```bash
curl -fsSL https://raw.githubusercontent.com/reConNico/claude-skills/main/skills/git-knowledge-vault/install.sh | bash
```

Shared team vault (clones it, or adds the remote to an existing local vault):

```bash
curl -fsSL https://raw.githubusercontent.com/reConNico/claude-skills/main/skills/git-knowledge-vault/install.sh | bash -s -- --remote git@github.com:your-org/knowledge-vault.git
```

The installer

- copies the skill to `~/.claude/skills/git-knowledge-vault/` and writes `config.env` with the vault path,
- creates the vault (or clones it, or uses an existing one) and adds `_index.md`, `projects/` and `_templates/project/` if the vault has no index yet,
- activates the pre-commit secret scan in the vault (`core.hooksPath`, a global hooks path keeps running),
- registers four hooks in `~/.claude/settings.json` (with a backup; other hooks stay untouched),
- installs the `/vault-init` slash command.

Options: `--vault PATH`, `--remote URL`, `--notes DIR` (notes in a subfolder of the repository), `--no-hooks`, `--uninstall`. Running the installer again updates the skill and keeps your settings. Uninstalling leaves the vault itself untouched.

## Team setup

1. One person creates an empty **private** repository and installs with `--remote <url>`. The first sync pushes the structure.
2. Everyone else runs the same command. Every Claude session now starts with the team's current state of each project.
3. Optional: open the vault folder in Obsidian, with the Obsidian Git plugin for people who edit by hand. The pre-commit scan covers its commits too.

Conflicts stay rare because Claude keeps edits small, appends decisions and writes one session log per session. If a pull fails, the session start tells Claude, and Claude tells you.

## Getting existing projects in

- Inside a project folder run `/vault-init` (optionally `/vault-init <slug>`). Claude reads README, manifests, CI config and Git history (never `.env`, keys or dumps) and fills in the project folder, marking assumptions and listing open questions.
- For many projects at once: `~/.claude/skills/git-knowledge-vault/tools/vault-init-all.sh` runs headless Claude Code over every folder in `~/projects` (or the folders you name; `--dry-run` first).

## Settings

Environment variables override `config.env`:

| Variable | Default | Meaning |
|---|---|---|
| `CLAUDE_VAULT` | `~/knowledge-vault` | Git repository of the vault |
| `CLAUDE_VAULT_NOTES` | empty | Subfolder with the notes (empty = repository root) |
| `CLAUDE_VAULT_INTERVAL` | `1200` | Seconds between two Stop hook reminders |
| `CLAUDE_VAULT_MIN_LINES` | `40` | New transcript lines before a reminder makes sense |
| `CLAUDE_VAULT_DISABLE` | `0` | `1` switches everything off |

Opt out for a single project with an empty `.no-vault` file in its folder. Sync by hand with `~/.claude/skills/git-knowledge-vault/hooks/sync.sh`, scan by hand with `hooks/scan.sh <folder>`. The sync log is in `~/.cache/git-knowledge-vault/sync.log`.

## Good to know

- The vault holds client and project knowledge. Keep the repository **private**, even though this skill is public.
- A secret that was committed before the hooks existed stays in the Git history. Rotate it.
- Notes can be in any language. Claude follows the language and structure the vault already uses.
