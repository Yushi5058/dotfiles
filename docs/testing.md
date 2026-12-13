# Tests and CI

`tests/run.sh` is the single entry point. Local runs and both CI workflows call
it, so the two hosts can never disagree about what "green" means.

```bash
./tests/run.sh      # everything; exits non-zero on any failure
```

No test framework: the dotfiles repo has no package manager of its own and CI
images differ, so every check is plain bash. Optional tools are skipped with a
notice (bare checkout), never silently passed.

## What runs

| # | Check | Tool | Fails when | Skipped if missing |
|---|---|---|---|---|
| 1 | bash syntax | `bash -n` | any `scripts/*.sh` does not parse | never |
| 2 | shellcheck | `shellcheck -S warning` | warning or worse in `scripts/` | shellcheck |
| 3 | templates | `chezmoi execute-template` + `bash -n` + shellcheck | a `.chezmoiscripts/*.tmpl` fails to render or the result does not parse | chezmoi |
| 4 | systemd units | `systemd-analyze verify` | any diagnostic, even though it exits 0 | systemd-analyze |
| 5 | lua syntax | `luac -p` | a nvim lua file does not parse | luac/luajit |
| 6 | unit tests | `tests/unit/*.sh` | an assertion fails | never |

Design notes:

- **Templates are checked after rendering.** Raw `.tmpl` files trip shellcheck's
  SC1083 on chezmoi's `{{ }}` braces, which never reach the installed script.
  The suite renders each template with fixture data (`ci@example.invalid`) and
  lints the output — the artifact that actually runs on the machine.
- **Units are verified against stub binaries.** `systemd-analyze verify`
  resolves `ExecStart=` paths, which only exist after `chezmoi apply`; the suite
  rewrites them to stubs in a temp dir first, so it works on a checkout and in a
  container.
- **`systemd-analyze verify` exits 0 for unknown keys**, so the suite treats any
  output as a finding.

## Unit tests

`tests/unit/*.sh` are plain bash, sourcing `tests/lib/assert.sh`
(`assert_eq`, `assert_exists`, `assert_missing`, then `finish`). `finish` prints
the per-file tally and returns non-zero on failure — the harness reports it.

Scripts that need to be testable without root or without touching the real
system expose seams via environment variables with production defaults. Example,
`pacman-cache-clean.sh`:

```bash
CACHE_DIR="${PACMAN_CACHE_DIR:-/var/cache/pacman/pkg}"
DB_LOCK="${PACMAN_DB_LOCK:-/var/lib/pacman/db.lck}"
```

The installed unit sets no environment, so the defaults are what runs on the
machine; the test points both at a temp dir and asserts every branch of both
delete rules plus the `db.lck` guard. Because such an override steers an
`rm -rf`, the path must be absolute and is refused for `/` and every top-level
system directory — the seam is a test hook, not a supported configuration knob.

Adding a test: drop `tests/unit/<name>.sh` (executable, sources the assert lib,
ends with `finish`) — the harness picks it up by glob.

## CI

| Host | Workflow | Runner |
|---|---|---|
| Codeberg | `.forgejo/workflows/ci.yml` | `docker` label of the self-hosted runner on this machine |
| GitHub (mirror) | `.github/workflows/ci.yml` | GitHub-hosted `ubuntu-latest` |

Both install shellcheck + a lua compiler + chezmoi and run `./tests/run.sh`.
chezmoi is installed by `tests/install-chezmoi-ci.sh`, which pins the release
version **and** verifies the tarball's SHA-256 — not `curl get.chezmoi.io | sh`,
which would execute whatever the network serves at build time.

The two images are not identical: `ubuntu-latest` relies on its preinstalled
coreutils/findutils/grep/sed/tar/curl and only adds shellcheck + lua, while the
Arch container installs everything explicitly. `systemd-analyze` presence
decides whether the unit check runs or is reported as skipped, so the summary
line — not an assumption — tells you which checks actually executed.

`tests/`, `.github/` and `.forgejo/` are listed in `.chezmoiignore`: they are
repo-only and never deployed into `$HOME`.

### Codeberg runner (self-hosted)

Codeberg does **not** host Actions (only special cases; their documented hosted
path is Woodpecker CI). A repository-runner connects outbound to Codeberg and
executes jobs locally, which is the setup used here.

| Piece | Location | Managed |
|---|---|---|
| Runner config | `dot_config/forgejo-runner/config.yml` | yes (no secret) |
| systemd user unit | `dot_config/systemd/user/forgejo-runner.service` | yes |
| Runner token | `~/.config/forgejo-runner/token.txt` (0600) | **no** — `.chezmoiignore` |

Flow: the unit declares
`LoadCredential=token.txt:%h/.config/forgejo-runner/token.txt`, systemd copies
it into a per-service `$CREDENTIALS_DIRECTORY`, and `config.yml` reads it with
`token_url: file:$CREDENTIALS_DIRECTORY/token.txt` — so the token never sits in a
file the runner parses or in this repo.

```bash
systemctl --user enable --now podman.socket       # job backend (rootless podman)
systemctl --user enable --now forgejo-runner
journalctl --user -u forgejo-runner -f            # "declared successfully" = wired
```

Jobs run in rootless podman because `docker_host` points at the podman socket
while the workflow asks for `runs-on: docker`. Enabling Actions in the repository
(**Settings → Units**) is a one-time web-UI action; the runner record itself
lives on Codeberg.

**Security.** A self-hosted runner executes whatever the workflow file says, on
this machine, as this user. On a public repo anyone can open a PR that rewrites
`.forgejo/workflows/ci.yml`, and approving that run hands them a shell. Keep
*Settings → Actions → require approval for outside collaborators* on, never
approve runs from unknown forks, and treat the runner token as a credential —
rotating it means deleting the runner in the web UI and re-creating the token.

## Not gated (on purpose)

- **`shfmt`** — the existing scripts use aligned trailing comments that `shfmt`
  rewrites; gating it would mean a large formatting-only diff across files that
  otherwise pass review.
