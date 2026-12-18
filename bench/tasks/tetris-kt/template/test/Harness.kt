// Minimal test helpers. Use test("name") { ... } inside main(), then finish() at the end.
var testsFailed = 0
var testsRun = 0

fun test(name: String, body: () -> Unit) {
    testsRun++
    try { body(); println("ok   $name") } catch (e: Throwable) { testsFailed++; println("FAIL $name: $e") }
}

fun assertEq(actual: Any?, expected: Any?) {
    if (actual != expected) throw AssertionError("expected <$expected> but was <$actual>")
}

fun assertTrue(cond: Boolean, msg: String = "expected true") { if (!cond) throw AssertionError(msg) }

inline fun <reified T : Throwable> assertThrows(body: () -> Unit) {
    try { body() } catch (e: Throwable) { if (e is T) return; throw AssertionError("expected ${T::class.simpleName} but got $e") }
    throw AssertionError("expected ${T::class.simpleName} but nothing was thrown")
}

fun finish() {
    println("$testsRun tests, $testsFailed failed")
    if (testsFailed > 0) kotlin.system.exitProcess(1)
}
