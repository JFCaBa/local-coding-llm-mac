"""Shopping cart with discount codes."""
from shop.catalog import PRICES

DISCOUNT_CODES = {
    "SAVE10": ("percent", 10),
    "FIVEOFF": ("fixed", 5.0),
}


class Cart:
    def __init__(self):
        self.items = {}
        self.discount_code = None

    def add_item(self, sku, quantity=1):
        if sku not in PRICES:
            raise KeyError(f"unknown sku: {sku}")
        if quantity <= 0:
            raise ValueError("quantity must be positive")
        self.items[sku] = self.items.get(sku, 0) + quantity

    def remove_item(self, sku, quantity=1):
        if sku not in self.items:
            raise KeyError(f"not in cart: {sku}")
        self.items[sku] -= quantity

    def subtotal(self):
        return round(sum(PRICES[sku] * qty for sku, qty in self.items.items()), 2)

    def apply_discount(self, code):
        if code not in DISCOUNT_CODES:
            raise ValueError(f"invalid code: {code}")
        self.discount_code = code

    def total(self):
        subtotal = self.subtotal()
        if self.discount_code is None:
            return subtotal
        kind, amount = DISCOUNT_CODES[self.discount_code]
        if kind == "percent":
            subtotal -= amount
        else:
            subtotal -= amount
        return round(max(subtotal, 0.0), 2)
