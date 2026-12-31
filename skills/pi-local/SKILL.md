---
name: pi-local
description: Delegate one self-contained coding task to the local Pi model by running pi-local in a check loop. Use when the user explicitly asks for the local model / Pi / pi-local ("pregunta a Pi", "hazlo con el modelo local", "usa pi-local", "let the small model do it") to write or fix code, or to build a single-file web page or game, instead of Claude doing it. Do not use for a whole implementation plan with per-task reviews; that is the pi-driven-development skill (which uses pi-task, not pi-local).
---

# Delegating a task to pi-local

`pi-local` runs a local 35B coding model (Qwen4 on oMLX) that writes and edits code by itself. `--loop "CHECK" "TASK"` is the mode this skill uses: the model works in the current folder, runs your check command, feeds the failure back to itself, and repeats until the check passes (`exit 0`) or it runs out of attempts (`exit 1`). It is the point of the delegation: **you hand off a task whose success you can verify with a command, and you spend almost no Claude tokens on it.**

The model only sees the `TASK` text and the files on disk, never this conversation or the plan. Everything it needs must be in those two places.

## When to use it, and when not to

Use it when the user names the local model or clearly wants the cheap local model to do the work, and the task has a **checkable** definition of done (a test command, a build, a file that must appear). Good fits, from the repo's own benchmarks: fix or extend existing code, or write one new module, in Python/JS/Swift. It is weakest at Kotlin and at "write a whole module from scratch" in one shot.

Do not hand it design decisions, changes spread across many files, or anything where you cannot already say exactly what "done" means: do those yourself. If you cannot write a check that fails now and passes when done, this is not a `pi-local` task.

## Setup

Shell variables do not survive between Bash calls; re-set `PL` (and any path) in each call, with absolute paths.

1. Find the binary once per call:
   ```bash
   PL="$(bash "<base directory of this skill>/scripts/pi-local-path")" || exit
   ```
   It is `pi-local` in `PATH`, or the one at the root of the local-coding-llm repository. If this fails, stop and show the message (the model is not installed — run `./setup.sh` there).
2. **Work from the target project folder.** `cd` into it in the same Bash call that runs `pi-local`; that folder becomes the only place the model may write (in `--loop`, which is sandboxed). `pi-local` refuses to run from your home folder or from inside its own repository.
3. The model needs ~15 GB of RAM and, if the oMLX server is not already up, startup time (tens of seconds) on the first run. A plain `pi-local` call that started the server **shuts it down on exit**, so back-to-back tasks each pay startup. If you will run several tasks, keep the server warm instead:
   ```bash
   "$(dirname "$(readlink -f "$PL")")/serve-omlx.sh" >/dev/null 2>&1 </dev/null &     # stays up; pi-local reuses it and will not kill it
   ```

## The check: decide this before the brief

The check is a single shell command that **fails now and passes only when the task is done**. This is the whole contract — a check that already passes makes the loop meaningless, and a check the model can weaken (`pi-local --loop` runs it without asking) is not a check.

- Confirm the baseline, cheaply and without loading the model:
  ```bash
  "$PL" --check-only "<check command>" </dev/null; echo "exit=$?"
  ```
  Use `--check-only` again after to see what the model did. It runs the command in the same sandbox, capped at 300 s.
- Typical checks (run from the project root): Python `python3 -m unittest discover -s tests -t .`; JS `npm test`; Swift `swift test --disable-sandbox`; a one-file page `probar-html index.html`, or `probar-html --juego index.html` for a game. (`probar-html`, `leer-web` and `buscar-web` live in the repo's `bin/`: they are always on `pi-local`'s PATH; run them yourself with that absolute path.)
- Quote the check with single quotes if it contains `$TMPDIR` or other `$vars` you want expanded inside the sandbox, not in your shell.
- Install dependencies yourself first (`npm install`, `pip install`): the sandboxed loop has **no network** unless you pass `--net`, and asking the model to fetch them mid-run is slower and less reliable.

## The task brief

Write it narrow and literal, in English, one or two functions or one file. Pi cannot ask you questions in `--loop`. Include, in this order:

1. **What to produce**, with exact names and signatures, and the exact values, error cases and edges the check will exercise.
2. **Where**: the file(s) to create or change, and anything earlier it may rely on.
3. **How it is judged**: the check command, and "run it and make it pass".
4. **Constraints**: language/runtime version, libraries allowed or forbidden, "change nothing else".

> Good: `In shop/cart.py add Cart.total_with_tax(self, rate: float) -> float`: total after discount (self.total()), plus tax at rate (0.21 = 21%), rounded to 2 decimals; a negative rate raises ValueError. Change nothing else. Make tests/test_cart_tax.py pass: python3 -m unittest tests.test_cart_tax. Python 3.9, stdlib only.`

> Bad: `Write the cart module with discounts, taxes and stock, following good practices, and add tests.` (Whole module, no signatures, "good practices" is uncheckable, and Pi writes the tests that judge it.)

## Run it

Put every flag before the task text: the parser stops at the first non-flag argument, so `pi-local --loop "CHECK" "task" --max 6` sends `--max 6` to the model, not to the loop. A loop can take a long time (up to ~15 min per attempt × attempts), so **run it in the background** and wait for the completion notice rather than blocking:

```bash
cd /abs/project && "$PL" --protect-git --max 3 --loop '<check>' '<task brief>' </dev/null
```

- `--protect-git` (with `--loop`): keeps the project's `.git` read-only, so the model cannot plant git config that runs code later. Use it whenever the folder is a git repo. It protects only the root `.git`, not ones in subfolders.
- `--max N`: attempts, default 4. Prefer fewer, better briefs over many retries — a repeated failure means the brief was wrong, not that it needs another go.
- `--net`: grants outbound internet (npm, git, web) but, as the trade, closes reads of your home folder and the Keychain. Without it there is no network — the model can still read your home, it just cannot send it anywhere. Turn `--net` on only when the task truly needs it: with it the model can also send your *project's* contents out, so avoid it where there are secrets or a `.env`.

## Read the result

The loop prints `── Intento i de N`, then `── Comprobación (<cmd>): correcta | falla, código C` with the last lines of output, and ends with `── Terminado en N intento(s)` (exit 0) or `── Sigue fallando tras N intentos` (exit 1).

- **Exit 0 — done, but verify yourself.** First read the diff (outside a git repo, the files that changed), including any test files: `--loop` does not protect them. Only then re-run the check in your own shell (not `--check-only`): it runs code the model wrote, outside the sandbox. Trust the check, not the model's summary of what it did.
- **Exit 1 — the model could not pass the check.** Read the tail it printed. Fix the *brief* (too big, vague, missing a value the test needs) and relaunch; or split the task; or, if it was really a design job, do it yourself. A run that stops at an output limit means "ask for less code per step".
- **Exit 2** — an argument was rejected or the check could not run (`125/126/127`): that is your command, not the code. Fix it.

For anything you want to keep or debug, add `--keep /abs/dir`: it saves one line per attempt in `dir/attempts.tsv` (`attempt`, model exit, check exit), the check log, and the model's session under `dir/session`. Note each `pi-local` call starts a fresh conversation — the `--keep` session is a record, not a resume point; iterate by re-running with a better brief.

## Tell the user what happened

Since it is the local model, not Claude, that wrote the code, say which task went to `pi-local`, whether the check passed, and that you re-ran the check and reviewed the diff yourself. Flag anything you had to fix or split.

## Limits, in short

| | |
|---|---|
| Isolation | `--loop` is sandboxed: writes only to this folder + temp + its own sessions. Plain `pi-local` (no `--loop`) is **not** sandboxed — it is a TUI for a human and can change anything; do not drive tasks that way. |
| Network | none in the loop unless `--net`. Without it the model may read your home (but not send it out); with it, home reads close and the project can go out. Pre-install dependencies instead of fetching them mid-run. |
| Time | ~15 min per attempt, 300 s per check; model load on first run (~15 GB). |
| Model | strong at Python/JS/Swift narrow tasks; weak at Kotlin and big from-scratch modules. |
| Not here | plan-driven, per-task-reviewed delegation → `pi-driven-development` (uses `pi-task`). |
