# AGENTS.md

## Project overview

Personal dotfiles managed with **chezmoi**. Codeberg is `origin`, GitHub is a push mirror.

- Origin: `git@codeberg.org:yushi_61/dotfiles.git` (also in `origin.pushurl`)
- Mirror: `github` (`git@github.com:Yushi5058/dotfiles.git`)
- Source dir: `~/local/share/chezmoi` (chezmoi source of truth, target `$HOME`)

## Commands

```bash
chezmoi apply --dry-run --exclude=scripts   # verify changes without touching $HOME
chezmoi apply                               # apply managed files to $HOME
chezmoi update                              # pull & apply from remote
bash -n <script.sh>                         # syntax-check any script before commit
./tests/run.sh                              # full test suite (syntax, shellcheck, templates, units, CI gate)
```

Package sync is automatic via `run_once_after_setup-packages.sh` (idempotent — skips already-installed packages, needs interactive sudo on first run).

## Conventions

- `dot_<path>` = source maps to `~/.<path>` (e.g. `dot_config/` → `~/.config/`). **`dot_etc/` → `~/.etc/` — a staging area, not `/etc`** (chezmoi's destination is always `$HOME`; no config overrides it). Reaching real `/etc` needs a privileged `install` from a `.chezmoiscripts/run_onchange_*` script (pattern: `weekly-upgrade`, `pacman-cache-clean`, `bluetooth`), or a documented one-time manual copy.
- `*.tmpl` = templated files (`dot_gitconfig.tmpl`, `dot_config/sway/config.tmpl`, `.chezmoi.toml.tmpl`) — machine vars: email, gpg_key, displays.
- `.chezmoiscripts/run_once_*` = one-shot scripts, run during apply.
- Package lists `dot_config/packages/base.txt` (pacman) + `aur.txt` (AUR): **alphabetical, one per line, no dupes**. After edits, verify `pacman -Qqm` foreign count matches aur.txt entries.
- `tests/run.sh` must pass before a PR is opened; CI (`.github/workflows/ci.yml`, `.forgejo/workflows/ci.yml`) runs the same script, so green locally = green there. The `.forgejo` job runs on the self-hosted runner (`dot_config/forgejo-runner/`, token via systemd `LoadCredential`, never in the repo). Details in `docs/testing.md`.
- Agent skills live in `dot_config/opencode/skills/<name>/SKILL.md` (chezmoi-managed, `~/.config/opencode/skills/`). Keep project facts in this file and `docs/` — skills reference them instead of duplicating. `tests/unit/skills.sh` validates frontmatter, a `Use when` trigger, and that no credential-shaped strings slip in.
- `docs/` = detailed docs (floorp, nextdns, dfir, hardware, fresh-install). README stays a concise overview — move detail to docs/, never bloat README.
- `dot_config/opencode/AGENTS.md` = opencode **global** behavior (caveman mode) — chezmoi-managed, not repo instructions.

## Commit rules & workflow

- Conventional Commits (`feat:` `fix:` `chore:` `docs:`), subject ≤ ~70 chars, only body when "why" isn't obvious.
- Commits are GPG-signed (`gpgsign` on).
- **Everything ships through a PR — no direct pushes to `main`:**
  1. `git checkout -b <type>/<short-desc>` from an up-to-date `main`.
  2. Commit(s), then `git review` — internal LGTM gate, runs *before* any PR is opened.
  3. `git push -u origin <branch>` — `origin.pushurl` puts the branch on Codeberg **and** GitHub in one push.
  4. Open the PR on both hosts: `tea pr create -t "<title>" -d "<body>"` (from the repo dir) and `gh pr create -R Yushi5058/dotfiles --head <branch>`.
  5. Merge **only on Codeberg**: `tea pr merge <index> -s squash` (appends `(#N)`, matches existing history). Never `gh pr merge` — a second independent merge tips GitHub ahead and breaks non-force `git-mirror-sync`.
  6. `git-mirror-sync` (or its daily timer) replays the squash commit to GitHub, then `gh pr close --comment "merged on Codeberg as <sha>"` (squash commits don't auto-close the GitHub PR) and delete the branch locally and on both hosts.
- `git mirror` pushes all branches + tags; `git mirror-setup` wires any repo into the origin/mirror layout (idempotent; the clone hook calls it). It leaves repos alone when the first remote is not on codeberg/github (AUR PKGBUILD clones, upstream checkouts) or when its path has no `owner/repo` — paru's cache would otherwise be rewritten to a nonexistent Codeberg repo. `git-mirror-sync` (daily systemd timer) replays Codeberg web-side changes to GitHub; `--prune` deletes stale GitHub branches. Opt a repo out with `git config mirror.skip true`.
- Never `force-push` external mirrors unless explicitly asked. `git-mirror-sync` is non-force on purpose.

## Security

- **No secrets in this repo.** Never commit: `.ssh/`, `.gnupg/`, machine-local `~/.config/chezmoi/chezmoi.toml` (holds gpg key id + email).
- `.ssh`/.gnupg transfer between machines happens via `scripts/migrate.sh` (croc + 7z), not the repo.
- Kill-switches: any file in `.chezmoiignore` is deliberately not managed — don't re-add without asking.