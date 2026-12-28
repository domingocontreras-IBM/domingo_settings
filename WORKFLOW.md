# Agent workflow

How changes run by agents go from a request to a merged PR. Each stage is a separate agent with a fresh context, so it judges the work instead of defending its own. The main session runs the stages and merges. The owner agrees on the request, then reads the final summary. Everything in between runs without them unless a stage needs a decision.

Everything in [AGENTS.md](AGENTS.md) still applies at every stage.

## Handoff files

Each change gets a folder `.work/<branch>/` in its worktree. `.work/` is gitignored. Every stage reads what came before it and writes one file:

| File | Written by | Contains |
|---|---|---|
| `brief.md` | main session | The owner's request in their words, decisions already agreed, and what's out of scope |
| `plan.md` | planner | Decisions with a one-line reason each, exact file changes, the test list, doc changes, the commit message, the PR title and body, and what was verified versus assumed. Anything only the owner can decide goes under "Questions" at the top. |
| `impl.md` | implementer | PR number, head SHA, each deviation from the plan and why, and the fail-before proof for each new test |
| `review-<n>.md` | reviewer, round n | The SHA reviewed, findings with labels, what was fixed in which commit, and what was left and why |

The PR review on GitHub carries the same findings, so the history survives after `.work/` is deleted.

## 1. Plan

- Read `brief.md`, AGENTS.md, TESTING.md, and the code involved.
- Prototype risky parts in a scratch copy or a private tmux server, never in the worktree.
- Decide, don't list options.
- The main session reads every plan. It shows the plan to the owner only when the Questions go against what the brief agreed. Otherwise implementing starts right away.

## 2. Implement

- Follow the plan. Record each deviation in `impl.md` with the reason.
- For each new test, show it fails without the change: revert the change, run the file, then restore.
- `make check`, `gitleaks git`, and `gitleaks dir .` pass before the PR opens.

## 3. Review and fix

- Review with the pr-review-procedure steering, against the brief, the plan, and AGENTS.md.
- Post one PR review. Its first line names the reviewed SHA. Label each finding `Blocker:`, `Non-blocking:`, or `Question:`.
- Fix every Blocker and every cheap, in-scope Non-blocking finding. Each behavior fix gets a test that fails without it. Leave Questions for the main session.
- A test that fails even once gets explained and fixed, not rerun until it passes. Run a new or changed test file at least 10 times in a loop before calling it stable.

## 4. Re-review when the fixes are big

After a fix round, the main session compares the fixes with what was reviewed (`git diff <reviewed-sha>..HEAD`). Another review round is needed if any of these is true:

1. A Blocker was fixed.
2. The fixes change more than 50 lines of non-test, non-doc code, or more than a third of the PR's original non-test, non-doc code.
3. The fixes touch a file the PR didn't change before.
4. The fixes change a behavior described in the plan, KEYMAPS.md, or the PR body.

A new reviewer reviews only that diff. After two re-review rounds, if a third would still be needed, the main session asks the owner instead of merging.

## 5. Merge

The main session:

1. Merges `main` into the branch and resolves conflicts so both sides' changes survive.
2. Runs `make check` on the result and waits for the `lint` check.
3. Posts a short approval comment naming the SHA, then squash-merges.
4. Checks that `main` matches the tree that was tested, and removes the worktree.
5. Reports to the owner: what shipped, how to try it, what wasn't verified, and anything that went wrong.
