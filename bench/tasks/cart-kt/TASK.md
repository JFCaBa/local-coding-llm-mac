This repository is a small Kotlin shopping-cart library (`src/`) with tests in `test/` (`test/Harness.kt` has the test helpers).
Run the tests with: ./test.sh

Do the following, working autonomously until you are done:

1. Run the test suite and investigate the failures.
2. Fix the bugs in `src/` so that all existing tests pass. Do NOT modify or delete the existing tests.
   - Removing items must never leave an item with quantity 0 (or negative) in the cart, and trying to remove more units than are in the cart must throw IllegalArgumentException without changing the cart.
3. Add a method `Cart.totalWithTax(rate: Double): Double` that returns the total after any discount, plus tax at `rate` (e.g. 0.21 for 21%), rounded to 2 decimals. A negative rate must throw IllegalArgumentException.
4. Add at least two tests for `totalWithTax` to `test/CartTest.kt`.
5. Run the full test suite again and make sure everything passes.
6. Finish with a short summary of what you changed.
