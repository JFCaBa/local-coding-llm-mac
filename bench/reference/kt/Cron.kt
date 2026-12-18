import java.time.LocalDateTime

private val MONTHS = "JAN FEB MAR APR MAY JUN JUL AUG SEP OCT NOV DEC".split(" ").withIndex().associate { it.value to it.index + 1 }
private val DAYS = "SUN MON TUE WED THU FRI SAT".split(" ").withIndex().associate { it.value to it.index }
private val NUM = Regex("[0-9]+")

private fun field(s: String, lo: Int, hi: Int, names: Map<String, Int> = emptyMap()): Set<Int> {
    val out = mutableSetOf<Int>()
    fun v(x: String): Int {
        names[x.uppercase()]?.let { return it }
        require(NUM.matches(x) && x.toInt() in lo..hi) { x }
        return x.toInt()
    }
    for (e in s.split(",")) {
        val slash = e.indexOf('/'); val b = if (slash >= 0) e.substring(0, slash) else e; val p = if (slash >= 0) e.substring(slash + 1) else ""
        require(slash < 0 || (NUM.matches(p) && p.toInt() >= 1)) { e }
        val (a, z) = when {
            b == "*" -> lo to hi
            "-" in b -> b.split("-", limit = 2).let { v(it[0]) to v(it[1]) }
            else -> v(b).let { it to if (slash >= 0) hi else it }
        }
        require(a <= z) { e }
        out += (a..z step (p.ifEmpty { "1" }.toInt()))
    }
    return out
}

fun nextRun(expr: String, after: LocalDateTime): LocalDateTime {
    val p = expr.trim().split(Regex(" +")).filter { it.isNotEmpty() }
    require(p.size == 5) { expr }
    val mi = field(p[0], 0, 59); val h = field(p[1], 0, 23); val d = field(p[2], 1, 31); val m = field(p[3], 1, 12, MONTHS)
    val w = field(p[4], 0, 7, DAYS).map { it % 7 }.toSet()
    val t = after.withSecond(0).withNano(0).plusMinutes(1); var day = t.withHour(0).withMinute(0)
    val or = p[2][0] != '*' && p[4][0] != '*'
    repeat(366 * 41) {
        if (day.monthValue in m) {
            val a = day.dayOfMonth in d; val b = day.dayOfWeek.value % 7 in w
            if (if (or) a || b else a && b) for (H in h.sorted()) for (I in mi.sorted()) { val c = day.withHour(H).withMinute(I); if (c >= t) return c }
        }
        day = day.plusDays(1)
    }
    throw IllegalArgumentException("never")
}
