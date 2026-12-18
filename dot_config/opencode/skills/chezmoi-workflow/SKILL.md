---
name: chezmoi-workflow
description: Add, edit, move, or remove a chezmoi-managed file in this dotfiles repo — source-path mapping, templates, .chezmoiignore, dry-run before apply, and installing something into the real system. Use whenever a request touches dotfiles, a config file under $HOME, a systemd unit, or anything that needs sudo to deploy.
---

# chezmoi workflow

## Ground truth

Facts live in the repo, not here: see `AGENTS.md` for conventions and
`.chezmoiignore` for what never deploys. If this skill and those disagree,
they win — fix whichever drifted.

## Procedure

1. **Find the source path.** `chezmoi source-path ~/.config/foo` or
   `chezmoi managed | grep foo`. Editing the live file only changes this
   machine and will be overwritten.
2. **Map the path** (`dot_` → `.`, depth-first):
   - `dot_config/foo` → `~/.config/foo`
   - `dot_local/bin/executable_x` → `~/.local/bin/x` (`dot_` → `.`, while
     `executable_` is an attribute prefix that adds `+x`)
   - `*.tmpl` → rendered before writing; data comes from `chezmoi data`
   - **`dot_etc/` → `~/.etc/` — staging, NOT `/etc`.** chezmoi always targets
     `$HOME`; nothing overrides it.
3. **Edit in the source dir**, never the target.
4. **Prove it:** `chezmoi apply --dry-run --exclude=scripts` first, then
   `chezmoi apply`. Confirm with `chezmoi status` (no output = in sync) and
   `chezmoi diff`.
5. **Repo-only paths** (tests, CI, readme, scripts) must be listed in
   `.chezmoiignore`, otherwise they land in `$HOME`. Verify:
   `chezmoi managed | grep -E '(tests|scripts|\.github|\.forgejo)'` → empty.
6. Run `./tests/run.sh` before committing (see `dual-host-pr` for shipping).

## Deploying into the real system (`/etc`, `/usr/local/bin`)

`dot_etc` cannot do this. The pattern used in this repo: a
`.chezmoiscripts/run_onchange_after_<thing>.sh.tmpl` that, when its embedded
`sha256sum` of the source changes, installs the file with a privileged
`install`, reloads the affected service, and is idempotent on re-run.
Reference implementations: `weekly-upgrade`, `pacman-cache-clean`,
`bluetooth-main.conf`.

Rules for that pattern:

- hash the payload so unrelated applies do not re-trigger privileged work —
  `include` paths are relative to the chezmoi source dir, exactly as in the
  existing scripts, e.g.
  `{{ include "scripts/pacman-cache-clean.sh" | sha256sum }}`;
- `sudo install -Dm644` (creates parent dirs, keeps owner root), never `cp`,
  never a symlink into `$HOME`;
- after installing, verify the live file (`grep`/`systemctl show`) and print
  what changed;
- everything the script needs must already exist, or be created by it —
  no hidden prerequisite on a previous manual step.

## Traps

- **Never manage secrets.** `~/.config/zsh/conf.d/99-secrets.zsh` and
  `~/.config/forgejo-runner/token.txt` are unmanaged and listed in
  `.chezmoiignore`. Machine-local `~/.config/chezmoi/chezmoi.toml` (email, gpg
  key id) is simply never added to the repo in the first place.
- **Some files are unmanaged on purpose** (CopyQ rewrites its own config on
  every change) — check `.chezmoiignore` comments before "fixing" one.
- **`chezmoi apply` prompts** when a managed file changed since chezmoi wrote
  it (`--force` overrides). Confirm the diff first; `--force` silently
  discards local edits.
- Template edits need `chezmoi execute-template` or a dry-run to catch syntax
  errors; the suite also renders every `.tmpl`.

## Approval points

Ask before: applying anything that writes outside `$HOME` or restarts a
service, `--force` over a locally modified file, deleting managed files,
editing `.chezmoiignore`, or touching anything that holds credentials.

## Evidence to report

`chezmoi diff` (or `--dry-run` summary), `chezmoi status` after apply, and
the resulting `./tests/run.sh` result. State which machine needs an apply.
