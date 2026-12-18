---
name: dual-host-pr
description: Ship a change in this repo or any repo wired with git-mirror-setup — branch, review gate, one push covering Codeberg and GitHub, PRs on both hosts, squash merge on Codeberg only, mirror sync, cleanup. Use when committing, pushing, opening or merging a PR.
---

# Dual-host PR flow

Codeberg is `origin`; GitHub is a push mirror. `origin.pushurl` lists both
URLs, so one `git push` updates both. History must stay identical on both
hosts, which constrains how merges happen.

## Invariants

- Never commit on `main`. Always a branch off an up-to-date `main`.
- **Merge only on Codeberg** (`tea pr merge`). A second independent merge on
  GitHub (`gh pr merge`) creates a different tip commit; the non-fast-forward
  `git-mirror-sync` then refuses the repo.
- Never force-push a mirror or a shared branch unless explicitly asked.
- GitHub PRs are for visibility; they get closed after the Codeberg merge
  replays.

## Procedure

```bash
git fetch origin --prune
git checkout main && git merge --ff-only origin/main
git checkout -b <type>/<short-desc>          # feat/ fix/ docs/ chore/ test/

# … work, then prove it: ./tests/run.sh (see docs/testing.md)

git add -A && git commit -S                    # commit first: the review gate reads
                                               # committed work, untracked files are
                                               # invisible to it ("nothing to review")
git branch --set-upstream-to=origin/main      # so the gate has a diff range
git review                                    # LGTM gate; fix findings, then
git commit -S --amend --no-edit                # amend and re-review
git push -u origin <branch>                   # lands on Codeberg AND GitHub
tea pr create -t "<title>" -d "<body>" -b main          # Codeberg
gh pr create -R <gh-owner>/<repo> --head <branch> --base main \
  --title "<title>" --body "<body>"                      # GitHub mirror
tea pr merge <index> -s squash                # appends (#N), matches history
git fetch origin && git-mirror-sync            # replay squash to GitHub
gh pr close <n> -R <gh-owner>/<repo> \
  --comment "Merged on Codeberg as <sha> (squash); mirrored by git-mirror-sync."
git checkout main && git merge --ff-only origin/main
git branch -D <branch> && git push origin --delete <branch>
```

Finish by asserting both hosts agree:
`git rev-parse --short origin/main` equals
`git ls-remote github refs/heads/main | cut -c1-7`.

## PR body

What changed, why (the failure it prevents), and the verification actually
run — commands plus their outcome. No claims without output. Repo-wide rules
stay in `AGENTS.md`; this file only describes the procedure and its traps.

## Failure modes seen here

- **`gh pr merge`** → divergent tips, mirror sync reports the repo failed.
  Recover by fast-forwarding Codeberg to GitHub only if one is a strict
  ancestor; otherwise ask.
- **`--force-with-lease` with two pushurls**: the lease is compared against
  every target, so a stale GitHub side rejects the push with
  `stale info`. Push the GitHub remote explicitly with that ref's own SHA in
  the lease: `git push --force-with-lease=<branch>:<sha> github <branch>`.
- **CI red on one host only**: `.forgejo` jobs run in `archlinux` (no `node`,
  no `actions/checkout`), `.github` runs on `ubuntu-latest`. Check the job log
  before assuming the code is wrong.

## Approval points

Ask before: force-pushing anything, merging with a failing/pending gate,
deleting a branch that has unpushed work, or rewriting published history.
