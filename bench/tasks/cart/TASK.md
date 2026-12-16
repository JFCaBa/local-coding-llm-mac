This repository is a small Python shopping-cart library (`shop/`) with tests in `tests/`.
Run the tests with: python3 -m unittest discover -s tests -t .

Do the following, working autonomously until you are done:

1. Run the test suite and investigate the failures.
2. Fix the bugs in `shop/` so that all existing tests pass. Do NOT modify or delete the existing tests.
   - Removing items must never leave an item with quantity 0 (or negative) in the cart, and trying to remove more units than are in the cart must raise ValueError without changing the cart.
3. Add a method `Cart.total_with_tax(rate)` that returns the total after any discount, plus tax at `rate` (e.g. 0.21 for 21%), rounded to 2 decimals. A negative rate must raise ValueError.
4. Add at least two tests for `total_with_tax` to `tests/test_cart.py`.
5. Run the full test suite again and make sure everything passes.
6. Finish with a short summary of what you changed.
