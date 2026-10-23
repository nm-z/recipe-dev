# Rules for reviving closed PRs in nm-z/recipe-dev

You revive closed pull requests so the lead can review them. Reopen means: the PR is open again, as a DRAFT, rebased on current code, ready for review.

## Setup (archy: `ssh archy`)
- Git repo with all refs: `/home/nate/work/fl-derive` (remote `origin` = github.com/nm-z/recipe-dev). Make your OWN worktree off the PR's base (almost always `origin/minimal`):
  `cd /home/nate/work/fl-derive && git fetch origin && git worktree add -b <your-branch> /home/nate/work/fl-revive-<name> origin/minimal`
- Get the old PR's commits: `git fetch origin pull/N/head:refs/review-tmp/prN`; read them with `git log`, `git show`; apply with `git cherry-pick`/`git rebase --onto`. Delete `refs/review-tmp/*` refs when done.
- Read the old PR (`gh pr view N -R nm-z/recipe-dev --comments`), its linked issue, and the closing reason before touching code.
- Build (background it, ~2 min): `cp -al /home/nate/work/fl-compile-cache/target <worktree>/target` then `cd <worktree> && CARGO_TARGET_DIR=$PWD/target cargo build --release --color never`. CPU only.
- Read `AGENTS.md` in your worktree and follow it: tabs, no inline Rust tests, no test-only code paths, no new files Recipe depends on, remove obsolete code completely.

## The banned-word bot
A GitHub Action closes any PR where an added line, the PR title, the PR body or a commit message contains the word "test" (any case, includes tests/testing/tested). Before every push check:
`git diff origin/minimal...HEAD | rg -in '^\+.*test'` prints nothing, and `git log origin/minimal..HEAD --format=%B | rg -i test` prints nothing, and the PR title/body have no "test". If the original change added test files or inline tests, drop them (AGENTS.md forbids them anyway) and rewrite wording ("check", "verify", "probe", "evidence").

## Reopening
1. Push your revived branch. Use the PR's original head branch name if it is free or you may overwrite it (it belongs to a closed PR); otherwise `revive/<original-branch>`.
2. Try `gh pr reopen N -R nm-z/recipe-dev` (works only if the head branch still exists on origin with the same name). If GitHub refuses, create a NEW draft PR: `gh pr create --draft`, body starting `Revives #N`.
3. Make sure the PR is a draft: `gh pr ready --undo <PR>`.
4. Every PR must link, fix or close an issue: put `Fixes #X` / `Refs #X` in the body (X = the original issue). Do not overclaim: say what is verified and what is not.
5. Body ends with:
   🤖 Generated with [Claude Code](https://claude.com/claude-code)

   https://claude.ai/code/session_01LfDcCAHL8kjQyrCYaRBN86
6. Never push to `minimal` or `langium`; never merge; never close other PRs.

## Commits
Imperative subject referencing the issue, trailer lines:
`Co-Authored-By: <your model name> <noreply@anthropic.com>` and `Claude-Session: https://claude.ai/code/session_01LfDcCAHL8kjQyrCYaRBN86`; commit with `git commit -F <file>`.

## When NOT to reopen
If the original was rejected on merit and you cannot fix the stated flaw, or a merged PR already replaced it, or the change is already in current code: leave it closed and report why in one line. Do not reopen to look busy.

## Hard rules
No GPUs, runtimes, `/mnt/flash-hold`, `/home/nate/codex/flash-holder`, or processes you did not start. No `pkill`/`pgrep -f` (exact PIDs only). No Python. Use `rg`, not grep. Edit with exact-match edits, not blind regex. archy disk is at 94%: no big copies; delete your scratch; leave your worktree in place for review. Any claim needing a GPU is "not verified (GPU)".

## Your final message is the notice to the lead
For every PR in your assignment: old number → result (reopened as #N / new PR #M / left closed + reason), URL, what you changed vs the original (rebase conflicts, reworded lines), build result, what is verified and what is not. Ask in your final message if something is genuinely ambiguous rather than guessing.
