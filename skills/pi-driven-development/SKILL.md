---
name: pi-driven-development
description: Use when executing an implementation plan and the user wants the local Pi model (pi-task) to implement tasks instead of Claude subagents
---

# Pi-Driven Development

You plan and review; Pi, a local 35B model, writes the code. `pi-task` runs Pi in a sandbox, checks the result and writes a short report. This is superpowers' subagent-driven-development (SDD) with another implementer and **no commits per task**.

**The point is to spend fewer Claude tokens.** For each Pi run, read `report.md` and nothing else: never `pi.log`, `session/`, `diff.patch` or `failed.patch`.

As in SDD, do not pause between tasks, and record decisions in the ledger as `Ruling:` lines. Stop only for an irreversible or destructive operation, a security-sensitive action, a side effect outside this worktree, a plan too broken to follow, or exit 3 (below).

## Setup

Shell variables do not survive between Bash calls: set `PT`, `WS`, `SDD` and `OUT` to their absolute paths in each call that uses them (`WS=/abs/path; ...`). Run everything from the repository's root.

1. `bash "<base directory of this skill>/pi-task-path"` prints `PT`, the path of `pi-task`; it need not be in the PATH. If it fails, stop and show the message.
2. `bash "<base directory of this skill>/sdd-path"` prints `SDD`. If it fails, stop and show the message. If the `consenso` skill is not available, stop and say so.
3. Isolated workspace: superpowers:using-git-worktrees. Never start on main/master without the user's consent.
4. `bash "$SDD/scripts/sdd-workspace" PLAN_FILE` prints `WS`. If `$WS/progress.md` exists, go to **Resuming**. If not, create it with the first line `# SDD ledger — plan: <plan file path>`.
5. Write the snapshot tool. It never touches the real index and commits nothing:

   ```bash
   cat > "$WS/snap.sh" <<'SNAP'
   #!/bin/bash
   # snap.sh [BASE FILE]: prints a tree id of the working tree (untracked files included, ignored ones not);
   # with BASE and FILE, also writes the diff from tree BASE to it in FILE
   set -eu
   cd "$(git rev-parse --show-toplevel)"
   d="$(mktemp -d)"; trap 'rm -rf "$d"' EXIT; export GIT_INDEX_FILE="$d/index"
   git read-tree HEAD; git add -A; t="$(git write-tree)"
   [ $# = 0 ] || git diff-tree -r --stat -p -U10 "$1" "$t" > "$2"
   echo "$t"
   SNAP
   ```
6. Read the plan and its spec once. If the plan has not been through the `consenso` skill, do that now and finish with it before step 7, because it may edit the plan. If most tasks are tiny (about 10 lines or fewer, tests aside), this skill saves nothing: say so, delete `$WS` and use superpowers:executing-plans instead, unless the user asked for Pi knowing it. Run the scan in `$SDD/references/preflight.md`.
7. **The user's own changes.** Append `git status --short` and `PLAN_BASE <output of bash "$WS/snap.sh">` to the ledger, before you change anything else. From here on do not edit the plan or the spec, not even checkboxes. Tell the user, in one message: which files already had changes (they stay out of the commit), and not to edit this checkout or use git in it while a task runs, because a failed task puts every file back as it was, their edits included.
8. Build output (`__pycache__/`, `.build/`, `build/`, `node_modules/`...) must be git-ignored, or it ends up in the commit. Add what is missing to `.gitignore`. If such output was already there, untracked, take PLAN_BASE again now, and add `.gitignore` by hand to the final commit. Install dependencies yourself: Pi has no network.
9. If the project has tests, check that they pass inside Pi's sandbox. If they fail here, Pi can never pass. Bash timeout: 330000 ms.

   ```bash
   "$(dirname "$(readlink -f "$PT")")/pi-local" --protect-git --check-only "<test command>" > "$WS/baseline.log" 2>&1; echo "exit $?"; tail -n 20 "$WS/baseline.log"
   ```
10. Read `pi-brief-guide.md`, next to this file: which tasks go to Pi, briefs and checks.

## Per task

**Design work and tasks that touch many files** go to a Claude subagent (**Claude as implementer**, below). **Tiny tasks** (see the guide) you do yourself. Everything else goes to Pi. If a plan task is too big for the guide, split it before launching; that is not a split round.

1. **Tests first.** The task's tests must be in the repository before launch. If the plan has their code, copy it into place; if it has none, write them. They go in `--protect`.
2. **Brief.** `bash "$SDD/scripts/task-brief" PLAN_FILE N` writes `$WS/task-N-brief.md`. Put a header on it, as the guide says, in `$WS/task-N-pi.md`.
3. **Launch.** Create OUT, outside the repository:

   ```bash
   R="${XDG_STATE_HOME:-$HOME/.local/state}/pi-task/runs"; mkdir -p "$R"; mktemp -d "$R/<repo>-task<N>-XXXX"; bash "$WS/snap.sh"
   ```
   Append `Task N: launched — TASK_BASE <tree> — <OUT>` to the ledger. For the pieces of a split task, keep the TASK_BASE of the first launch. Then, with the Bash tool and `run_in_background: true`:

   ```bash
   "$PT" --out "$OUT" --brief "$WS/task-N-pi.md" --check "<command>" --protect <test path>
   ```
   Repeat `--protect` per path. Wait for the completion notice; do not poll. **Until it arrives, change nothing in the repository**, not even the next task's tests: pi-task would take it for Pi's work. `$WS` is safe.
4. **Read `$OUT/report.md`** and append `Task N: <PASS|split k|claude> — <report path>` (k = split round).

| Result | What you do |
|---|---|
| `PASS` (exit 0) | Review the task. If a note counts build files that git does not ignore, add them to `.gitignore`. |
| `FAIL`, `TAMPERED`, `TIMEOUT` (exit 1) | The tree is back as it was before the launch (files Pi added are in `$OUT/removed`). Split (below). |
| `CHECK_BROKEN` (exit 2) | Your check or tests are wrong, not Pi: the note says why. Fix them and relaunch with a new OUT. |
| exit 3 | Infrastructure, not the task. Do not split or go on with other tasks or Claude subagents. Stop and show the user the note in `report.md` verbatim or, if there is no report, what the command printed. If pi-task could not restore the tree, the note has a recovery command: show it, do not run it. Only if pi-task rejected your own arguments, fix them and relaunch. |
| killed (exit 130, 143) | The tree is **not** restored. Stop and show the recovery command it printed (see **Resuming**). |

**Splitting: at most two rounds per original task.**
- Round 1: split the task into smaller pieces, each with its own brief, check and OUT (`task<N>.<k>`), and launch them one by one. Pieces that pass stay in the tree.
- When a piece fails, stop that round. Round 2: split everything still pending into smaller pieces.
- If a piece fails in round 2, a Claude subagent does everything still pending.
- Only the last piece needs the check of the whole task. Review once, when nothing is pending.

### Review

**Small changes wait for the final review**: if Pi passed at the first launch, or it was a tiny task; it has at most 30 changed lines in at most 2 files (see `report.md` or, if tiny, the guide), your tests aside; and it does not touch authentication, secrets, permissions, payments, concurrency or data deletion, nor interfaces that later tasks use. Append `Task N: complete (review deferred to final) — tests: <paths>`. Review every other task now.

Dispatch a subagent with `$SDD/task-reviewer-prompt.md` and `model: sonnet`. It expects commits and there are none, so fill it in like this:

- `[BRIEF_FILE]`: `$WS/task-N-pi.md`. If the task was split or Claude did any of it, `$WS/task-N-brief.md`.
- `[REPORT_FILE]`: `$OUT/report.md` for what Pi did (all of them if split), `$WS/task-N-report.md` for what a Claude subagent did. If there are both, list both and say who did what. Only for Pi's, add: "pi-task wrote this report, not the implementer, a local model. The test evidence is its status and the check output: the check failed before the task and passes after it. Do not open the session or pi.log."
- `[DIFF_FILE]`: `$OUT/diff.patch`. If the task was split or Claude did part of it, the file from `bash "$WS/snap.sh" TASK_BASE "$WS/review-N.diff"`.
- Replace the Base and Head lines, and the sentence with the `git diff` commands for a missing file, with: "There are no commits for this task: the change is in the working tree and the diff file is all of it. It has no commit list. If it is missing, say so and stop. You may read a changed file where a hunk is cut short."
- Add: "Commit steps in the brief do not apply." Only for tests that you wrote, add: "The controller wrote these tests, not the implementer, and they may not be in the diff; read them: <paths>."

For "Cannot verify" items, follow `$SDD/references/cannot-verify.md`. Minor findings go to the ledger (`Task N: minor (deferred): ...`). When the review is clean, append `Task N: complete (review clean)`. Start the next task only then.

**If it finds something** (spec ❌, Critical or Important), read `$SDD/references/fix-loop.md`, with these changes:
- **Round 1 is Pi's**, once: a brief with the findings verbatim, the files and the signatures, and a new OUT. If a finding changes behaviour, first write a test that fails and protect it. If all are structure or style, launch with `--no-precheck`, because the check already passes.
- **If that run is `FAIL`, `TAMPERED` or `TIMEOUT`, or findings remain, rounds 2-5 are Claude subagents'** (a fresh one in round 2, resumed in 3). A failed fix is not split.
- Re-review with `$SDD/re-review-prompt.md` and the same replacements. The report and the diff are that run's or, for a subagent, `$WS/task-N-report.md` and `snap.sh` from a tree taken just before the fix.

### Claude as implementer

Take the tree first (`bash "$WS/snap.sh"`); it is TASK_BASE if the task has none yet. Use `$SDD/implementer-prompt.md` with an explicit `model`, changing:
- `[BRIEF_FILE]` is `$WS/task-N-brief.md` and `[REPORT_FILE]` is `$WS/task-N-report.md`, also in the ledger and in fix rounds. It writes the tests that do not exist yet.
- Step 4, "Commit your work": "Do not commit, stage or stash anything. Leave the changes in the working tree."
- In the report, "Commits created": "Files changed".
- If Pi tried before: give it the paths of `report.md` and `failed.patch`, as a record of what did not work.

Then review as above.

## Final

1. `bash "$WS/snap.sh" PLAN_BASE "$WS/final.diff"`: the whole plan, untracked files included, without the user's earlier changes.
2. Run the project's whole test suite with the command of Setup 9.
3. Whole-branch review as in `$SDD/references/final-review.md`, but do not run `review-package` (it needs commits). In `$SDD/../requesting-code-review/code-reviewer.md`, replace the "Git Range to Review" section with: "There are no commits. The whole change is in <WS>/final.diff; read it, do not look for a commit range." For tasks with `review deferred to final`, add: "Nobody reviewed these tasks. Check each against its brief and tests and give a spec verdict per task: <each `task-N-brief.md` and its test files>." Without those verdicts the review is not done. For its single fix wave, take a tree before it; the re-review gets the `snap.sh` diff from that tree.
4. Run step 1 again and then the `consenso` skill with `--diff "$WS/final.diff"`. Its default, `git diff HEAD`, misses new files and includes the user's changes. Apply what is agreed and repeat the tests.
5. **One commit.** Take the last tree (`bash "$WS/snap.sh"`, NOW below) and stage only the plan's changes:

   ```bash
   git diff --cached --quiet && git diff-tree -r -p --binary PLAN_BASE NOW | git apply --cached --whitespace=nowarn && git diff --cached --stat
   ```
   If it fails, the user had staged changes, theirs and the plan's touch the same lines, or a file that was already untracked at PLAN_BASE (`does not exist in index`), such as the plan itself, changed later: stop, say which, and ask. Check that the list has only the plan's files, then commit. Do not push unless the user asks.
6. Finish as `final-review.md` says: list every `Ruling:`, delete `$WS`, then superpowers:finishing-a-development-branch. Tell the user which earlier changes are still uncommitted, the plan and spec files included.

## Resuming

Read `$SDD/references/resuming.md` and the ledger. If it has no PLAN_BASE, continue Setup from step 5. Tasks with `complete` are done, although git has no commits for them. For a task that was launched and has no result:
- `OUT/report.md` exists: go on from it.
- It does not, and pi-task is still running (its pid is in `${XDG_STATE_HOME:-$HOME/.local/state}/pi-task/lock/pid`): wait with this, in the background:

  ```bash
  P="$(cat "${XDG_STATE_HOME:-$HOME/.local/state}/pi-task/lock/pid")"; while [ ! -f "$OUT/report.md" ] && kill -0 "$P" 2>/dev/null; do sleep 20; done
  ```
- Neither: pi-task was killed. **That does not restore the tree**, which may have half of Pi's work. Stop and tell the user, with TASK_BASE and the command that recovers it, from the repository: `"$PT" --recover "$OUT"`. It also replaces later edits; their copy stays in `$OUT/removed`.

## Limits

- One `pi-task` at a time, and no `pi-local` meanwhile.
- Up to 20 minutes per attempt (15 for Pi, 5 for the check), 3 attempts by default (`--max`).
- Pi: 69,632 tokens of context, 12,288 of output per turn.
- Pi and the check cannot write to `.git`, so Pi cannot commit. No network either; `--net` gives it to both, only if the task needs it.
- With `--net` in a git worktree, git commands run by Pi or the check cannot read the repository.
- git-ignored files are not checked or restored.
- Swift needs `swift test --disable-sandbox`, and a `Package.swift` before launch. Xcode and Gradle are not supported: those tasks go to Claude.
- Not in the repository that contains pi-task.

## Rationalizations

| Excuse | Reality |
|---|---|
| "I'll read pi.log to understand the failure" | It spends the tokens this saves. Split the task. |
| "Pi failed and it's small, I'll fix it myself" | Only after two split rounds, and then a subagent does it. Tiny is decided before launching. |
| "Pi says it passes" | Only pi-task's status counts. |
| "I'll write the next tests while Pi works" | A failure would remove them. Draft them in `$WS`. |
| "I'll commit this task to be safe" | One commit, at the end, after consenso. |
