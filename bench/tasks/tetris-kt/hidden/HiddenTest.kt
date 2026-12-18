var hp = 0
fun t(name: String, body: () -> Unit) { try { body(); hp++; println("PASS $name") } catch (e: Throwable) { println("FAIL $name: $e") } }
fun <T> eq(a: T, b: T) { if (a != b) throw AssertionError("$a != $b") }
fun ok(c: Boolean) { if (!c) throw AssertionError("false") }
fun seq(s: String): () -> String { var i = 0; return { s[i++ % s.length].toString() } }
fun g(s: String, w: Int = 10, h: Int = 20) = Tetris(width = w, height = h, next = seq(s))
fun c(x: Tetris) = x.cells().map { "${it.first},${it.second}" }.sorted().joinToString(" ")
fun P(s: String) = s.split(" ").sorted().joinToString(" ")
fun main() {
    t("spawn") { eq(c(g("I")), P("1,3 1,4 1,5 1,6")); eq(c(g("O")), P("0,4 0,5 1,4 1,5")); eq(c(g("T")), P("0,4 1,3 1,4 1,5")); eq(c(g("L", w = 7)), P("0,4 1,2 1,3 1,4")) }
    t("initial state") { val x = g("TJ"); eq(x.current, "T"); eq(x.score, 0); eq(x.lines, 0); eq(x.gameOver, false); eq(x.grid.size, 20); ok(x.grid.all { r -> r.size == 10 && r.all { it == null } }) }
    t("walls") { val x = g("T"); var n = 0; while (x.left()) n++; eq(n, 3); eq(c(x), P("0,1 1,0 1,1 1,2")); n = 0; while (x.right()) n++; eq(n, 7) }
    t("rotate clockwise") { val x = g("T"); eq(x.rotate(), true); eq(c(x), P("0,4 1,4 1,5 2,4")); val j = g("J"); j.rotate(); eq(c(j), P("0,4 0,5 1,4 2,4")) }
    t("four rotations are identity") { for (k in "IOTSZJL") { val x = g(k.toString()); val b = c(x); repeat(4) { eq(x.rotate(), true) }; eq(c(x), b) } }
    t("same piece twice spawns unrotated") { val x = g("T"); val b = c(x); x.rotate(); x.drop(); eq(c(x), b) }
    t("wall kick order") { val x = g("I"); x.rotate(); while (x.left()) {}; eq(c(x), P("0,0 1,0 2,0 3,0")); eq(x.rotate(), true); eq(c(x), P("2,0 2,1 2,2 2,3")); val y = g("I"); y.rotate(); while (y.right()) {}; eq(y.rotate(), true); eq(c(y), P("2,6 2,7 2,8 2,9")) }
    t("rotate that does not fit") { val x = g("I", w = 4, h = 2); val b = c(x); eq(x.rotate(), false); eq(c(x), b) }
    t("down and lock") { val x = g("OT", h = 4); eq(x.down(), true); eq(x.down(), true); eq(x.down(), false); eq(x.grid[3][4], "O"); eq(x.grid[2][5], "O"); eq(x.current, "T") }
    t("drop distance") { val x = g("IO"); eq(x.drop(), 18); eq(x.grid[19][3], "I"); eq(x.drop(), 17) }
    t("single line") { val x = g("I", w = 4); x.drop(); eq(x.score, 100); eq(x.lines, 1); ok(x.grid.flatten().all { it == null }) }
    t("double line") { val x = g("O", w = 4); while (x.left()) {}; x.drop(); while (x.right()) {}; x.drop(); eq(x.score, 300); eq(x.lines, 2) }
    t("tetris") { val x = g("I", w = 4); for (i in 0 until 4) { x.rotate(); if (i % 2 == 1) { while (x.right()) {} } else { while (x.left()) {} }; if (i == 2) x.right(); if (i == 3) x.left(); x.drop() }; eq(x.score, 800); eq(x.lines, 4) }
    t("rows above fall, rows independent") { val x = g("TIO", w = 4, h = 8); x.drop(); x.drop(); eq(x.lines, 1); eq(x.grid[7].count { it != null }, 3); eq(x.grid.size, 8); eq(x.grid.map { System.identityHashCode(it) }.toSet().size, 8) }
    t("game over freezes") { val x = g("O", h = 4); x.drop(); x.drop(); eq(x.gameOver, true); val s = x.grid.toString(); eq(listOf<Any>(x.left(), x.right(), x.rotate(), x.down(), x.drop()), listOf<Any>(false, false, false, false, 0)); eq(x.grid.toString(), s) }
    t("random by default") { val x = Tetris(); ok("IOTSZJL".contains(x.current)); val y = Tetris(width = 12); eq(y.grid[0].size, 12) }
    println("hidden passed $hp")
}
