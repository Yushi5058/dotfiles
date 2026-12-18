---
name: verify-claims
description: Adversarially verify work reported as done — spawn an independent verifier that never sees the producer's reasoning, demand evidence for every claim, return PASS/FAIL/PARTIAL. Use when a summary says "verified", "fixed" or "tests pass", after multi-file changes, and before merging anything that changed behaviour.
---

# Verify claims

Self-verification is not verification. An agent that wrote the change will
explain it as correct; its explanation is not evidence.

## When to verify

- before opening or merging a PR that touched more than one file;
- any report containing "verified", "confirmed", "tests pass", "no remaining
  references", "root cause found";
- after a fix that changed behaviour someone depends on (CI, systemd, LSP,
  clipboard, networking).

Trivial single-line edits and pure-docs changes do not need this.

## How

1. Collect the **request**, the **diff** (`git diff main...HEAD`), and the
   repo facts (`AGENTS.md`, relevant `docs/`). Do **not** pass the producer's
   summary, commit message rationale, or chat history — the verifier must
   reach its own conclusions.
2. Spawn an independent verifier (`subagent` with a review agent) and give it
   the raw material plus the claim list.
3. The verifier must attempt to falsify each claim, not confirm it.

## What the verifier checks

| claim type | how to test it |
|---|---|
| "fixes X" | reproduce X's trigger, or show the code path where X can no longer occur |
| "tested / suite green" | run the command; compare output to the claim |
| "no remaining references" | grep/ripgrep the whole tree, including docs and scripts |
| "only affects Y" | read the full diff; name anything unrelated it touches |
| "config is valid" | parse it with the real tool, not a regex |
| "deployed/active" | query live state (`systemctl`, `chezmoi status`, API) |

Also check for what a summary tends to hide: secrets in the diff, scope creep,
deleted tests, claims whose evidence is a fabricated-looking command output,
and version-specific assumptions stated as facts.

## Output

```
VERDICT: PASS | FAIL | PARTIAL
| claim | evidence | ok |
|---|---|---|
| "omnisharp fully removed" | rg -n omnisharp → no matches in dot_config/ | ✅ |
| "only roslyn attaches" | headless nvim → clients=1 name=roslyn | ✅ |
| "114 MB freed" | du -sh mason/packages → 1.5G (was 1.6G) | ✅ |
Unresolved risks:
- <anything not provable locally>
```

`FAIL` blocks the merge. `PARTIAL` may proceed only with the risk written into
the PR body. Keep the producer's fix work separate from the verifier's report.

## Relation to `git review`

`git review` judges quality of a diff (same model family, sees the author's
framing). This skill judges **truth of the claims** with a clean context.
Both run before merge: review for design, this for honesty.
