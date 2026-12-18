import java.time.LocalDateTime
var hp = 0
fun t(name: String, body: () -> Unit) { try { body(); hp++; println("PASS $name") } catch (e: Throwable) { println("FAIL $name: $e") } }
fun D(y: Int, mo: Int, d: Int, h: Int = 0, mi: Int = 0, s: Int = 0, ns: Int = 0): LocalDateTime = LocalDateTime.of(y, mo, d, h, mi, s, ns)
val A = D(2026, 1, 15, 10, 30, 20, 5_000_000) // Thursday
fun q(e: String, w: LocalDateTime, a: LocalDateTime = A) { val r = nextRun(e, a); if (r != w) throw AssertionError("$e: $r != $w") }
fun raises(e: String) { try { nextRun(e, A) } catch (x: IllegalArgumentException) { return }; throw AssertionError("no exception for '$e'") }
fun fast(body: () -> Unit) { val t0 = System.nanoTime(); body(); if (System.nanoTime() - t0 > 3_000_000_000L) throw AssertionError("too slow") }
fun main() {
    t("every") { q("* * * * *", D(2026, 1, 15, 10, 31)) }
    t("strict") { q("30 10 * * *", D(2026, 1, 16, 10, 30), D(2026, 1, 15, 10, 30)); q("30 10 * * *", D(2026, 1, 16, 10, 30)) }
    t("step") { q("*/20 * * * *", D(2026, 1, 15, 10, 40)); q("5/20 * * * *", D(2026, 1, 15, 10, 45)); q("10-30/7 * * * *", D(2026, 1, 15, 11, 10)) }
    t("list") { q("0 8,12-14/2,23 * * *", D(2026, 1, 15, 12, 0)); q("0  9   * * *", D(2026, 1, 16, 9, 0)) }
    t("sunday") { q("0 0 * * 0", D(2026, 1, 18)); q("0 0 * * 7", D(2026, 1, 18)); q("0 0 * * 5-7", D(2026, 1, 16)); q("0 0 * * 6-7", D(2026, 1, 18), D(2026, 1, 17, 5)) }
    t("names") { q("0 0 1 mar *", D(2026, 3, 1)); q("0 0 * * Mon-FRI", D(2026, 1, 19), D(2026, 1, 16, 3)); q("0 0 1 feb,JUN *", D(2026, 6, 1), D(2026, 2, 1)) }
    t("or") { q("0 0 20 * MON", D(2026, 1, 19)); q("0 0 17 * MON", D(2026, 1, 17)) }
    t("and when star") { q("0 0 */10 * MON", D(2026, 5, 11)); q("0 0 13 * *", D(2026, 2, 13)) }
    t("month end") { q("0 0 31 * *", D(2026, 3, 31), D(2026, 1, 31)); q("59 23 31 12 *", D(2026, 12, 31, 23, 59)); q("* * * * *", D(2027, 1, 1), D(2026, 12, 31, 23, 59, 59)) }
    t("leap") { fast { q("0 0 29 2 *", D(2028, 2, 29)); q("0 0 29 2 *", D(2104, 2, 29), D(2096, 2, 29)); q("0 0 29 2 */7", D(2032, 2, 29)) } }
    t("never") { fast { for (e in listOf("0 0 31 2 *", "0 0 30 feb *", "0 0 31 4,6,9,11 *")) raises(e) } }
    t("or rescues never") { q("0 0 31 2 MON", D(2026, 2, 2)) }
    t("bad") { for (e in listOf("", "* * * *", "* * * * * *", "60 * * * *", "* 24 * * *", "* * 0 * *", "* * 32 * *", "* * * 13 *", "* * * 0 *", "* * * * 8", "5-1 * * * *", "*/0 * * * *", "a * * * *", "1,,2 * * * *", "1- * * * *", "-5 * * * *", "*/ * * * *", "* * * foo *", "JAN * * * *", "1/2/3 * * * *")) raises(e) }
    println("hidden passed $hp")
}
