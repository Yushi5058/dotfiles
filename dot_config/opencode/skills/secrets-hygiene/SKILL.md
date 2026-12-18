---
name: secrets-hygiene
description: Keep credentials out of this repo, configs, diffs, PR bodies and terminal transcripts — where secrets may live, what to scan before committing, how to report a finding without leaking it, and what to rotate after exposure. Use when a change adds configuration that reads a secret, before any commit, and whenever command output or a file might contain a token.
---

# Secrets hygiene

## Where secrets are allowed to live

| kind | location | managed? |
|---|---|---|
| shell-safe exports (API keys, tokens) | `~/.config/zsh/conf.d/99-secrets.zsh` (0600) | no — `.chezmoiignore` |
| CI runner token | `~/.config/forgejo-runner/token.txt` (0600) | no — `.chezmoiignore` |
| machine identity (email, gpg key id) | `~/.config/chezmoi/chezmoi.toml` | no (machine-local) |
| SSH / GPG material | `~/.ssh`, `~/.gnupg` | no, never |
| everything else | — | do not store |

Config files that need a secret reference it, never embed it:

- systemd: `LoadCredential=token.txt:%h/.config/…/token.txt` and read
  `$CREDENTIALS_DIRECTORY` at runtime;
- forgejo-runner: `token_url: file:$CREDENTIALS_DIRECTORY/token.txt`;
- shell/neovim: `vim.env.X` / `$X` exported from `99-secrets.zsh`.

## Scan before commit or push

```bash
git diff --cached                                    # read it, don't skim
git diff --cached | grep -nE '(ghp_|gho_|sk-[A-Za-z0-9]{16,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----|[0-9a-f]{32,})'
chezmoi managed | grep -E '(99-secrets|token\.txt|\.ssh|\.gnupg)'   # must be empty
```

Also check: `.chezmoiignore` still covers every secret path above; no secret
in a PR body, issue text, screenshot, or a `git commit -m` message (those land
in history); no secret echoed into a chat/tool transcript (redact as
`e413f0…`, first 6 chars only).

## If something leaked

1. Stop and tell the user — do not try to quietly rewrite history first.
2. Say exactly where it is reachable: working tree, commit N, remote branch,
   PR body, shell history, clipboard, logs, API audit log.
3. Rotate: for a CI runner token, delete the runner in the forge UI and create
   a new token; for an API key, revoke at the provider. Rotation is a user
   action — present the steps, do not attempt them.
4. Only then clean the artifact (config file, PR body, clipboard), and note
   that force-pushed history stays fetchable by SHA until the host garbage
   collects.

## Reporting

State the finding, the path, and the exposure window. Never print the secret
itself, and never paste a file that contains one into a transcript to "check"
it — grep for a prefix instead.

## Approval points

Ask before: deleting or rewriting anything that might contain a secret,
rotating credentials, or publishing a repo/branch that previously held one.
