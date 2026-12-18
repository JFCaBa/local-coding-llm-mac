private val SHAPES = mapOf(
    "I" to listOf("....", "####", "....", "...."), "O" to listOf("##", "##"), "T" to listOf(".#.", "###", "..."),
    "S" to listOf(".##", "##.", "..."), "Z" to listOf("##.", ".##", "..."), "J" to listOf("#..", "###", "..."), "L" to listOf("..#", "###", "..."))

class Tetris(val width: Int = 10, val height: Int = 20, next: (() -> String)? = null) {
    private val nextPiece: () -> String = next ?: { "IOTSZJL".random().toString() }
    private var rows: MutableList<MutableList<String?>> = MutableList(height) { MutableList<String?>(width) { null } }
    val grid: List<List<String?>> get() = rows
    var current = ""; private set
    var score = 0; private set
    var lines = 0; private set
    var gameOver = false; private set
    private var m: List<List<Boolean>> = emptyList()
    private var r = 0
    private var c = 0

    init { spawn() }

    private fun spawn() {
        current = nextPiece(); m = SHAPES.getValue(current).map { row -> row.map { it == '#' } }
        r = 0; c = (width - m.size) / 2
        if (!fits(m, r, c)) gameOver = true
    }
    private fun at(mm: List<List<Boolean>>, rr: Int, cc: Int) =
        mm.flatMapIndexed { i, row -> row.mapIndexedNotNull { j, v -> if (v) Pair(rr + i, cc + j) else null } }
    fun cells() = at(m, r, c)
    private fun fits(mm: List<List<Boolean>>, rr: Int, cc: Int) =
        at(mm, rr, cc).all { (y, x) -> y in 0 until height && x in 0 until width && rows[y][x] == null }
    private fun move(dr: Int, dc: Int): Boolean {
        if (gameOver || !fits(m, r + dr, c + dc)) return false
        r += dr; c += dc; return true
    }
    fun left() = move(0, -1)
    fun right() = move(0, 1)
    fun rotate(): Boolean {
        if (gameOver) return false
        val n = m.size; val rot = List(n) { i -> List(n) { j -> m[n - 1 - j][i] } }
        for (k in listOf(0, -1, 1, -2, 2)) if (fits(rot, r, c + k)) { m = rot; c += k; return true }
        return false
    }
    fun down(): Boolean {
        if (gameOver) return false
        if (move(1, 0)) return true
        for ((y, x) in cells()) rows[y][x] = current
        val kept = rows.filter { row -> row.any { it == null } }.toMutableList(); val n = height - kept.size
        while (kept.size < height) kept.add(0, MutableList<String?>(width) { null })
        rows = kept; lines += n; score += listOf(0, 100, 300, 500, 800)[n]; spawn(); return false
    }
    fun drop(): Int { if (gameOver) return 0; var n = 0; while (down()) n++; return n }
}
