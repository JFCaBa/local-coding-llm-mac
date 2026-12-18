import kotlin.math.abs

fun near(actual: Double, expected: Double) = assertTrue(abs(actual - expected) < 1e-9, "expected <$expected> but was <$actual>")

fun main() {
    test("subtotal") {
        val cart = Cart(); cart.addItem("apple", 4); cart.addItem("bread")
        near(cart.subtotal(), 4.25)
    }
    test("percent discount") {
        val cart = Cart(); cart.addItem("wine", 2); cart.applyDiscount("SAVE10")
        near(cart.total(), 21.6)
    }
    test("fixed discount") {
        val cart = Cart(); cart.addItem("cheese"); cart.applyDiscount("FIVEOFF")
        near(cart.total(), 2.8)
    }
    test("remove last unit drops item") {
        val cart = Cart(); cart.addItem("bread", 2); cart.removeItem("bread", 2)
        assertTrue("bread" !in cart.items, "bread still in cart: ${cart.items}")
    }
    test("remove more than in cart") {
        val cart = Cart(); cart.addItem("apple", 1)
        assertThrows<IllegalArgumentException> { cart.removeItem("apple", 3) }
    }
    finish()
}
