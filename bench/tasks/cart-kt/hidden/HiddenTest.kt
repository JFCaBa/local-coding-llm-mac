import kotlin.math.abs
var hp = 0
fun t(name: String, body: () -> Unit) { try { body(); hp++; println("PASS $name") } catch (e: Throwable) { println("FAIL $name: $e") } }
fun eqD(a: Double, b: Double) { if (abs(a - b) > 1e-9) throw AssertionError("$a != $b") }
fun <T> eq(a: T, b: T) { if (a != b) throw AssertionError("$a != $b") }
inline fun <reified E : Throwable> raises(body: () -> Unit) { try { body() } catch (e: Throwable) { if (e is E) return; throw AssertionError("got $e") }; throw AssertionError("nothing thrown") }
fun main() {
    t("percent discount") { val c = Cart(); c.addItem("cheese", 2); c.applyDiscount("SAVE10"); eqD(c.total(), 14.04) }
    t("fixed discount still works") { val c = Cart(); c.addItem("bread"); c.applyDiscount("FIVEOFF"); eqD(c.total(), 0.0) }
    t("remove to zero drops item") { val c = Cart(); c.addItem("wine", 3); c.removeItem("wine", 3); eq(c.items.toMap(), mapOf<String, Int>()) }
    t("remove partial") { val c = Cart(); c.addItem("wine", 3); c.removeItem("wine", 1); eq(c.items["wine"], 2) }
    t("remove too many raises and keeps cart") { val c = Cart(); c.addItem("apple", 2); raises<IllegalArgumentException> { c.removeItem("apple", 5) }; eq(c.items["apple"], 2) }
    t("tax no discount") { val c = Cart(); c.addItem("wine"); eqD(c.totalWithTax(0.21), 14.52) }
    t("tax after discount") { val c = Cart(); c.addItem("wine", 2); c.applyDiscount("SAVE10"); eqD(c.totalWithTax(0.1), 23.76) }
    t("tax rounds to cents") { val c = Cart(); c.addItem("bread"); eqD(c.totalWithTax(0.07), 2.41) }
    t("tax negative rate raises") { val c = Cart(); c.addItem("apple"); raises<IllegalArgumentException> { c.totalWithTax(-0.1) } }
    println("hidden passed $hp")
}
