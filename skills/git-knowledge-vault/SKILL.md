---
name: git-knowledge-vault
description: Keeps project knowledge as Markdown in a Git-synced vault (works as an Obsidian vault) that a whole team shares. Loads a project's context at session start, records status, decisions, architecture, open questions and session logs while working, and never stores secrets. Use whenever a session works on a project that has (or should get) a folder in the knowledge vault, when a SessionStart or Stop hook mentions the knowledge vault, and for "save this to the vault", "document this", "update the project notes", "what's the status of project X", "vault init".
---

# Git knowledge vault

Goal: every session on a project starts with the current state, new knowledge lands in the vault while you work, and the vault is shared with the team through Git. Credentials and secrets NEVER end up in it.

> The security rules below take precedence over everything else in this skill. When in doubt: do not store it.

## Where the vault is

- The SessionStart hook prints the notes folder, e.g. `Knowledge vault: /path/to/vault/notes`.
- Otherwise read `config.env` next to this file: `CLAUDE_VAULT` is the Git repository, `CLAUDE_VAULT_NOTES` the subfolder holding the notes (empty = repository root). Environment variables with the same names override the file.
- Below, `<notes>` means that notes folder and `<hooks>` the `hooks/` folder next to this file.

Access depends on the environment:
1. **Claude Code with the hooks installed:** work directly in `<notes>`. The hooks pull at session start, remind you during work, scan for secrets before every write, and commit + push at session end.
2. **Files reachable, but no Git** (e.g. a mounted folder in a sandbox): read and write files only, run no Git commands. Run the secret scan yourself before finishing (see Security). The next Claude Code session or the Obsidian Git plugin syncs.
3. **Vault not reachable at all:** say so briefly and deliver the updates as Markdown with their target path in the vault, following the same security rules.

## Structure (relative to `<notes>`)

```
_index.md                    # all projects, one line each: link, status, latest state
_templates/project/          # template for new projects
projects/
  <project-slug>/
    README.md                # overview: goal, client, stack, links, WHERE credentials live (never the credentials)
    status.md                # current state, next steps, blockers (always current, no history)
    decisions.md             # decision log, append only
    architecture.md          # tech, setup, commands, data flows (tech projects only)
    open-questions.md
    sessions/
      YYYY-MM-DD-short-title.md
```

If the vault already uses a different structure or language (e.g. localized folder and file names), follow the existing one instead of creating a parallel structure. Write notes in the language the vault already uses.

Frontmatter in every file:

```yaml
---
project: <slug>
type: readme | status | decisions | architecture | session | questions
status: active | paused | done
tags: [client/xyz, stack/abc]
updated: YYYY-MM-DD
---
```

## Workflow

### Session start
1. Determine the project (name, alias, repo or folder name of the working directory). Unclear: read `_index.md`, pick the match or ask briefly. If the session belongs to no project, stop using this skill.
2. New project: copy `_templates/project/` to `projects/<slug>/` (replace `{{title}}` and `{{date}}`) and add a line to `_index.md`.
3. Read `README.md`, `status.md`, `open-questions.md`, the last two session logs and the latest entries in `decisions.md`.
4. Summarize the state for the user in 2 to 4 lines ("Last state: …, next step: …"). Then continue normally.

### While working: store new knowledge right away
As soon as new knowledge appears, write it to the matching file, not only at the end:
- Decision made → append to `decisions.md`: `## YYYY-MM-DD: <decision>` plus reasoning and rejected alternatives.
- Tech, setup or commands changed or discovered → `architecture.md`.
- State or next steps changed → `status.md` (overwrite, do not append).
- Question raised or answered → `open-questions.md` (tick answered ones, note the answer).
- Goal, client, contacts or links changed → `README.md`.

In Claude Code the Stop hook reminds you after substantial work (then at most every 20 minutes). If the reminder comes and nothing is new: write nothing and end without comment.

### Session end (or when the user says "save" / "sync")
1. Session log `sessions/YYYY-MM-DD-short-title.md`: what was done, decisions, problems and their fix, changed files and systems, next steps.
2. Update `status.md` and the project's line in `_index.md`.
3. Sync: in Claude Code the SessionEnd hook does it (scan, commit, push). Sync now: `<hooks>/sync.sh`.
4. Tell the user in one line which files were updated.

## Working in a shared vault

The vault is shared through Git, so colleagues and their Claude sessions read and write the same files.
- Write for a reader without context: full names of systems, absolute dates, links instead of "as discussed".
- Keep edits small and focused on the lines that changed. That keeps merge conflicts rare.
- One session log per session and person. Never rewrite someone else's session log.
- Never delete a colleague's decision. Mark it as superseded instead.
- No opinions or judgments about people (clients, colleagues). Facts and agreements only.
- If the session start reported a failed pull or a conflict, tell the user before writing.

## Security: no secrets in the vault

### Never store (not even partially, shortened, encoded or "just briefly")
- Passwords, passphrases, PINs, 2FA and recovery codes, TOTP seeds
- API keys, access and refresh tokens, client secrets, webhook secrets, integration keys, app secrets, license keys
- Private keys and certificates (SSH, TLS, JWT signing keys), contents of `.pem` / `.key` files
- Connection strings with credentials (`mysql://user:pass@…`, `https://user:pass@…`, `DATABASE_URL=…`)
- Contents of `.env`, `auth.json`, config files with secrets, CI variables with values
- Session cookies, bearer headers, signed URLs
- Usernames of admin, server, FTP, database or hosting accounts
- Bank and payment data (IBAN, card numbers), ID and tax numbers
- Personal data of end customers (names, addresses, emails, orders), database dumps

### Instead: only the reference
- `Access: password manager → entry "Client XY Admin"`
- `API key is in .env on server prod-1, variable SHOP_API_KEY` (variable name yes, value never)
- Config snippets only with placeholders: `APP_SECRET=<SECRET>`
- Allowed: login URLs, hostnames, environment names, variable names, client contacts (name and role)

### When a secret shows up in the conversation or in tool output
- Do not copy it into the vault, replace it with `[REDACTED: <kind>]`.
- Tell the user once that it was not stored and where it belongs (password manager).
- Do not repeat the secret in your answer either.

### Technical safeguards (never bypass)
- **PreToolUse hook:** blocks every Write/Edit into the vault that looks like a secret. When blocked: redact the values or replace them with a reference and write again. Never route around the check via Bash, renaming or encoding.
- **pre-commit hook:** blocks commits containing secrets, also from the Obsidian Git plugin. Never use `--no-verify`.
- **Manual scan** (e.g. without hooks, or before delivering files): `<hooks>/scan.sh <notes>`. It prints only `file:line`; check and clean every hit.
- If a secret is found that was committed earlier: warn the user that it stays in the Git history and must be rotated.
- False positive (e.g. "token lifetime: 30 days"): rephrase the line. Change the patterns only with the user's consent (team-wide extra patterns go into `.vault-secret-patterns` at the vault root).

## Writing rules
- Separate facts from assumptions: mark assumptions with `(assumption)`.
- Never delete decisions, mark outdated ones: `→ superseded by [[decisions#YYYY-MM-DD: …]]`.
- Cross references as Obsidian wikilinks: `[[projects/<slug>/README|Project name]]`.
- Short, bullet points, most important first. Absolute dates (YYYY-MM-DD).
- In a project's code repository, create a `CLAUDE.md` pointing to the vault folder if none exists, also without secrets.
