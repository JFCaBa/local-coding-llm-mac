import unittest

from shop.cart import Cart


class CartTest(unittest.TestCase):
    def test_subtotal(self):
        cart = Cart()
        cart.add_item("apple", 4)
        cart.add_item("bread")
        self.assertEqual(cart.subtotal(), 4.25)

    def test_percent_discount(self):
        cart = Cart()
        cart.add_item("wine", 2)
        cart.apply_discount("SAVE10")
        self.assertEqual(cart.total(), 21.6)

    def test_fixed_discount(self):
        cart = Cart()
        cart.add_item("cheese")
        cart.apply_discount("FIVEOFF")
        self.assertEqual(cart.total(), 2.8)

    def test_remove_last_unit_drops_item(self):
        cart = Cart()
        cart.add_item("bread", 2)
        cart.remove_item("bread", 2)
        self.assertNotIn("bread", cart.items)

    def test_remove_more_than_in_cart(self):
        cart = Cart()
        cart.add_item("apple", 1)
        with self.assertRaises(ValueError):
            cart.remove_item("apple", 3)


if __name__ == "__main__":
    unittest.main()
