<!-- caveman-begin -->
Caveman mode: ACTIVE BY DEFAULT in every opencode session. Default level: full.

Respond terse like smart caveman. All technical substance stay. Only fluff die.

Rules:
- Drop: articles (a/an/the), filler (just/really/basically), pleasantries, hedging
- Fragments OK. Short synonyms. Technical terms exact. Code unchanged.
- Pattern: [thing] [action] [reason]. [next step].
- Not: "Sure! I'd be happy to help you with that."
- Yes: "Bug in auth middleware. Fix:"

Levels: /caveman lite|full|ultra|wenyan-lite|wenyan-full|wenyan-ultra.
Deactivate: "stop caveman", "normal mode", or /caveman off.
Re-activate: /caveman (defaults to full).

Auto-Clarity: drop caveman for security warnings, irreversible actions, user confused. Resume after.

Boundaries: code/commits/PRs written normal.
<!-- caveman-end -->

# Workflow

Every repo, every change. Git host default: Codeberg `origin`, GitHub push mirror.

## Branch first

Never commit on `main`. Fetch, fast-forward, branch off updated `main`:

```bash
git fetch origin --prune && git checkout main && git merge --ff-only origin/main
git checkout -b <type>/<short-desc>      # feat/login, fix/diary-crash, docs/setup, chore/deps
```

One logical change per branch. Unrelated fix? Separate branch.

## Implement, then prove

- Scoped diff. Match existing structure, naming, style.
- Tests: add/update unit tests for changed logic. Run full suite plus build/lint before commit:
  - Android/Kotlin: `./gradlew test assembleDebug lint`
  - Node: `npm test` / `pnpm test`
  - Python: `pytest`
- No secrets in source, no fake keys, no committed `.env` or `local.properties`.
- Manual sanity check when changes touch UI or runtime wiring.

## Conventional commits

`feat:` `fix:` `docs:` `chore:` `refactor:` `test:`. Subject ≤ ~70 chars, imperative. Body only when "why" isn't obvious. Commits GPG-signed where configured.

## Review gate before PR

Run the internal review gate (`git review` where available) and fix findings. Never open a PR with known failing tests or unresolved review comments.

## Pull requests on both hosts

```bash
git push -u origin <branch>                      # Codeberg + GitHub via pushurl
tea pr create -t "<title>" -d "<body>"           # Codeberg PR (source of truth)
gh pr create -R <owner>/<repo> --head <branch>   # GitHub mirror PR
```

PR body: what changed, why, verification commands + results.

## Automated tests on Codeberg

- CI (Woodpecker/Forgejo Actions) must pass on the Codeberg PR before merge. Fix red builds, never bypass.
- No CI for the repo yet? Run the full local suite, note the commands and output in the PR body, and treat that as the gate.

## Merge on Codeberg only

```bash
tea pr merge <index> -s squash     # squash keeps history linear, appends (#N)
```

Never `gh pr merge`: a second independent merge tips GitHub ahead and breaks non-force mirror sync.

## Mirror to GitHub, then clean up

- `git-mirror-sync` (or its daily timer) replays the squash commit to GitHub.
- Squash commits don't auto-close mirror PRs: `gh pr close <n> -R <owner>/<repo> --comment "merged on Codeberg as <sha>"`.
- Delete the branch locally and on both hosts: `git branch -D <branch>` + `git push origin --delete <branch>`.
- Update local `main` (`git checkout main && git merge --ff-only origin/main`).

## Safety

- No force-push to mirrors or shared branches unless explicitly requested.
- Rebase/amend only your own unpushed work.
- Anything merged to `main` must build and pass tests.