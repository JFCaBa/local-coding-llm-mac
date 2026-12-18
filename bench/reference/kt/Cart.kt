// Shopping cart with discount codes.
import kotlin.math.round

val DISCOUNT_CODES = mapOf(
    "SAVE10" to ("percent" to 10.0),
    "FIVEOFF" to ("fixed" to 5.0),
)

class Cart {
    private val _items = mutableMapOf<String, Int>()
    val items: Map<String, Int> get() = _items
    var discountCode: String? = null
        private set

    fun addItem(sku: String, quantity: Int = 1) {
        if (sku !in PRICES) throw NoSuchElementException("unknown sku: $sku")
        require(quantity > 0) { "quantity must be positive" }
        _items[sku] = (_items[sku] ?: 0) + quantity
    }

    fun removeItem(sku: String, quantity: Int = 1) {
        val have = _items[sku] ?: throw NoSuchElementException("not in cart: $sku")
        require(quantity in 1..have) { "cannot remove $quantity of $have" }
        if (have == quantity) _items.remove(sku) else _items[sku] = have - quantity
    }

    fun subtotal(): Double = round2(_items.entries.sumOf { PRICES.getValue(it.key) * it.value })

    fun applyDiscount(code: String) {
        require(code in DISCOUNT_CODES) { "invalid code: $code" }
        discountCode = code
    }

    fun total(): Double {
        var subtotal = subtotal()
        val code = discountCode ?: return subtotal
        val (kind, amount) = DISCOUNT_CODES.getValue(code)
        if (kind == "percent") {
            subtotal -= subtotal * amount / 100
        } else {
            subtotal -= amount
        }
        return round2(maxOf(subtotal, 0.0))
    }

    fun totalWithTax(rate: Double): Double {
        require(rate >= 0) { "negative rate" }
        return round2(total() * (1 + rate))
    }
}

fun round2(x: Double): Double = round(x * 100) / 100
