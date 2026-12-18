# Tasks that Pi solves

What the benchmark says (hidden tests passed):

| | Fix or extend existing code | New module | Total |
|---|---|---|---|
| Python/JS | almost all | almost all | 73/76 |
| Swift | 18/18 | 56/58 | 74/76 |
| Kotlin | 18/18 | 19/58 | 37/76 |

Pi is reliable in narrow tasks with tests. It fails when it has to write a whole module at once: Kotlin Tetris scored 0/32, and both runs stopped at the output limit (12,288 tokens per turn, `última parada: length` in the report): the first wrote no file, the second left a file that does not compile.

## Size

- One or two functions, or one file, per task.
- Never "write the whole module". Split by function: first the types and the simplest function, then one function per task.
- If the last stop was `length`, the next pieces must ask for much less code each.
- Design decisions, or changes across many files: Claude, not Pi.

## Tiny tasks: not for Pi

A task is tiny if you can already say exactly what to change and it is about 10 lines or fewer, tests aside. Its brief, run and review cost more tokens than the edit, so make it yourself:
1. `bash "$SDD/scripts/task-brief" PLAN_FILE N`: the reviewer needs it.
2. Write the test and see it fail. Then append `Task N: launched — TASK_BASE <output of snap.sh> — claude (tiny)` to the ledger.
3. Make the edit and run the check.
4. Go to **Review** in `SKILL.md`. There is no `report.md`: count the lines with `git diff --stat <TASK_BASE> "$(bash "$WS/snap.sh")"`. If it needs its own review, fill in the files as for a Claude subagent; you write `$WS/task-N-report.md`, in two lines.

## Brief

`task-N-pi.md` is a short header followed by the plan's task, in English:

```bash
{ cat <<'HEAD'
The tests for this task are already written in tests/test_cart.py. Make them pass.
Ignore any step below about writing tests, committing or asking for review.
Run the check with: python3 -m unittest tests.test_cart
Available from earlier tasks: `Cart.total() -> float` in shop/cart.py.
Constraints: Python 3.9, standard library only.
---
HEAD
cat "$WS/task-N-brief.md"; } > "$WS/task-N-pi.md"
```

Pi sees only this text and the repository, not the plan. So the brief must have:
- The files to change and the exact signatures.
- The exact values, errors and edge cases. If the tests expect it, say it.
- The plan constraints and the earlier interfaces that the task uses.

pi-task itself adds the list of protected paths and "do not commit". For the pieces of a split task, write the whole brief by hand; it is a few lines.

**Good:**

> In `shop/cart.py`, add `Cart.total_with_tax(self, rate: float) -> float`: the total after any discount (`self.total()`), plus tax at `rate` (0.21 is 21%), rounded to 2 decimals. A negative `rate` raises `ValueError`. Change nothing else. The tests are in `tests/test_cart_tax.py`; run them with `python3 -m unittest tests.test_cart_tax`.

**Bad:**

> Write the cart module with discounts, taxes and stock control, following good practices. Add tests.

It is a whole module, has no signatures, "good practices" cannot be checked, and Pi writes the tests that judge it.

## Tests and check

- The check must fail before the task and pass after it. If it already passes, you get `CHECK_BROKEN`; `--no-precheck` is only for structure or style fixes.
- It runs from the root of the repository, without network, for at most 300 seconds.
- If the whole suite is fast and was passing, use it: it also catches what Pi breaks elsewhere. For a piece of a split task, run only that piece's tests; the last piece runs the whole check.
- Protect all the tests with `--protect`, files or folders, but never a file that the task has to change.
- In Swift and Kotlin, tests that use code from a later piece do not compile, and then no test runs. Add each piece's tests just before launching it.

Typical checks:

| Project | `--check` |
|---|---|
| Python | `python3 -m unittest discover -s tests -t .` |
| JS | `npm test` |
| Swift (SwiftPM) | `swift test --disable-sandbox` (the sandbox cannot hold another one; slow) |
| Kotlin | `kotlinc src test -include-runtime -nowarn -d "$TMPDIR/t.jar" && java -cp "$TMPDIR/t.jar" CartTestKt` |

In `--check`, use single quotes around a command that has `$TMPDIR`: it must expand in the sandbox, not in your shell.
