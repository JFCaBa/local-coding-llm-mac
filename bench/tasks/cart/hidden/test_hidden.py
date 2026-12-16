import unittest

from shop.cart import Cart


class HiddenTest(unittest.TestCase):
    # bug 1: percent discount
    def test_percent_discount(self):
        c = Cart(); c.add_item("cheese", 2); c.apply_discount("SAVE10")
        self.assertEqual(c.total(), 14.04)

    def test_fixed_discount_still_works(self):
        c = Cart(); c.add_item("bread"); c.apply_discount("FIVEOFF")
        self.assertEqual(c.total(), 0.0)

    # bug 2: remove_item
    def test_remove_to_zero_drops_item(self):
        c = Cart(); c.add_item("wine", 3); c.remove_item("wine", 3)
        self.assertEqual(c.items, {})

    def test_remove_partial(self):
        c = Cart(); c.add_item("wine", 3); c.remove_item("wine", 1)
        self.assertEqual(c.items["wine"], 2)

    def test_remove_too_many_raises_and_keeps_cart(self):
        c = Cart(); c.add_item("apple", 2)
        with self.assertRaises(ValueError):
            c.remove_item("apple", 5)
        self.assertEqual(c.items["apple"], 2)

    # feature: total_with_tax
    def test_tax_no_discount(self):
        c = Cart(); c.add_item("wine")
        self.assertEqual(c.total_with_tax(0.21), 14.52)

    def test_tax_after_discount(self):
        c = Cart(); c.add_item("wine", 2); c.apply_discount("SAVE10")
        self.assertEqual(c.total_with_tax(0.1), 23.76)

    def test_tax_rounds_to_cents(self):
        c = Cart(); c.add_item("bread"); 
        self.assertEqual(c.total_with_tax(0.07), 2.41)

    def test_tax_negative_rate_raises(self):
        c = Cart(); c.add_item("apple")
        with self.assertRaises(ValueError):
            c.total_with_tax(-0.1)


if __name__ == "__main__":
    unittest.main()
