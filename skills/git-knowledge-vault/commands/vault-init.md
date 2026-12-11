---
description: Capture this project's knowledge in the knowledge vault for the first time (skill git-knowledge-vault)
argument-hint: "[project-slug]"
---
<!-- installed by git-knowledge-vault -->
Use the skill `git-knowledge-vault` and do an **initial inventory** of this project for the knowledge vault (notes folder: see the SessionStart message or `config.env` of the skill).

## Determine the project
- Slug: `$ARGUMENTS`. If empty: name of the Git root folder of the current directory.
- Use the folder `projects/<slug>/` in the notes folder. If it is missing: create it from `_templates/project/` (placeholders `{{title}}` → slug, `{{date}}` → today) and add it to `_index.md`.

## Sources (read only)
- `README*`, `CLAUDE.md`, `CHANGELOG*`, `docs/`, ADRs
- `package.json`, `composer.json`, `pyproject.toml`, `go.mod`, `Cargo.toml`, `Gemfile`, `docker-compose*.yml`, `.ddev/config.yaml`, `Makefile`, CI configuration: structure and names only, no values
- `.env.example` / `.env.dist`: variable names only
- Framework specific extension folders (plugins, apps, themes, modules): names only
- Git: `git remote -v` (URL without credentials), `git log --oneline -30`, `git branch -a`, date of the last commit

## Off limits: do not open, do not search
`.env`, `.env.local`, `.env.*.local`, `auth.json`, `*.pem`, `*.key`, `id_*`, `var/`, `vendor/`, `node_modules/`, uploaded media, database dumps (`*.sql`, `*.sql.gz`), logs.

## What gets filled in
- **README.md:** what it is about (1 to 3 sentences), type (client project / own product / internal tool / other), code path, repo URL, stack with versions, known environments and URLs.
- **architecture.md:** stack and setup, important commands to start, build and deploy, plugins and dependencies, integrations (payment, ERP, shipping, APIs), environments (hostnames only).
- **status.md:** current state derived from Git (last activity, topics of recent commits, open branches), clearly marked "(derived from Git)". Next steps only if visible from TODOs, issues or branches.
- **decisions.md:** only decisions documented somewhere (README, ADRs, CHANGELOG), with source. Invent nothing.
- **open-questions.md:** what is missing for the documentation, e.g. client, contact, live URL, hosting, project status.
- **sessions/<today>-vault-init.md:** short log: sources read, what was captured, what is open.
- **_index.md:** update the project's line (status, latest state in a few words).

## Rules
- Strict security rules from the skill: no passwords, keys, tokens, credentials, admin usernames or end customer data, only references.
- Mark assumptions with `(assumption)`. An open question is better than a guess.
- Do not overwrite existing, filled-in content in the vault, add to it.
- Change nothing in the project repository itself, commit nothing there.
- Do not commit in the vault, the sync does that.
- Finally run the secret scan on the project folder: `<skill>/hooks/scan.sh <notes>/projects/<slug>` and clean up every hit.
- Answer at the end: 3 to 5 lines on what was captured and which questions are open.
