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
| Codeberg | `.forgejo/workflows/ci.yml` | `docker` + `archlinux:latest` container |
| GitHub (mirror) | `.github/workflows/ci.yml` | `ubuntu-latest` |

Both install shellcheck + a lua compiler + chezmoi and run `./tests/run.sh`.
chezmoi is installed by `tests/install-chezmoi-ci.sh`, which pins the release
version **and** verifies the tarball's SHA-256 — not `curl get.chezmoi.io | sh`,
which would execute whatever the network serves at build time.

The two images are not identical: `ubuntu-latest` relies on its preinstalled
coreutils/findutils/grep/sed/tar/curl and only adds shellcheck + lua, while the
Arch container installs everything explicitly. `systemd-analyze` presence
decides whether the unit check runs or is reported as skipped, so the summary
line — not an assumption — tells you which checks actually executed.

Codeberg's Forgejo Actions is a **limited open alpha** and needs a registered
runner (hosted, or self-hosted per
[docs.codeberg.org/ci/actions](https://docs.codeberg.org/ci/actions/)).
Until one exists the `.forgejo` workflow is inert — the gate then is
`./tests/run.sh` run locally with its output recorded in the PR body. Woodpecker
CI is the alternative Codeberg path but needs a manual access request.

`tests/`, `.github/` and `.forgejo/` are listed in `.chezmoiignore`: they are
repo-only and never deployed into `$HOME`.

## Not gated (on purpose)

- **`shfmt`** — the existing scripts use aligned trailing comments that `shfmt`
  rewrites; gating it would mean a large formatting-only diff across files that
  otherwise pass review.
