private let shapes: [String: [String]] = [
    "I": ["....", "####", "....", "...."], "O": ["##", "##"], "T": [".#.", "###", "..."],
    "S": [".##", "##.", "..."], "Z": ["##.", ".##", "..."], "J": ["#..", "###", "..."], "L": ["..#", "###", "..."],
]

public final class Tetris {
    public let width: Int, height: Int
    public private(set) var grid: [[String?]]
    public private(set) var current = ""
    public private(set) var score = 0
    public private(set) var lines = 0
    public private(set) var gameOver = false
    private let nextPiece: () -> String
    private var m: [[Bool]] = []
    private var r = 0, c = 0

    public init(width: Int = 10, height: Int = 20, next: (() -> String)? = nil) {
        self.width = width; self.height = height
        nextPiece = next ?? { String("IOTSZJL".randomElement()!) }
        grid = Array(repeating: Array(repeating: nil, count: width), count: height)
        spawn()
    }

    private func spawn() {
        current = nextPiece(); m = shapes[current]!.map { $0.map { $0 == "#" } }
        r = 0; c = (width - m.count) / 2
        if !fits(m, r, c) { gameOver = true }
    }
    private func at(_ mm: [[Bool]], _ rr: Int, _ cc: Int) -> [[Int]] {
        var o: [[Int]] = []
        for (i, row) in mm.enumerated() { for (j, v) in row.enumerated() where v { o.append([rr + i, cc + j]) } }
        return o
    }
    public func cells() -> [[Int]] { at(m, r, c) }
    private func fits(_ mm: [[Bool]], _ rr: Int, _ cc: Int) -> Bool {
        at(mm, rr, cc).allSatisfy { p in p[0] >= 0 && p[0] < height && p[1] >= 0 && p[1] < width && grid[p[0]][p[1]] == nil }
    }
    private func move(_ dr: Int, _ dc: Int) -> Bool {
        if gameOver || !fits(m, r + dr, c + dc) { return false }
        r += dr; c += dc; return true
    }
    @discardableResult public func left() -> Bool { move(0, -1) }
    @discardableResult public func right() -> Bool { move(0, 1) }
    @discardableResult public func rotate() -> Bool {
        if gameOver { return false }
        let n = m.count; let rot = (0..<n).map { i in (0..<n).map { j in m[n - 1 - j][i] } }
        for k in [0, -1, 1, -2, 2] where fits(rot, r, c + k) { m = rot; c += k; return true }
        return false
    }
    @discardableResult public func down() -> Bool {
        if gameOver { return false }
        if move(1, 0) { return true }
        for p in cells() { grid[p[0]][p[1]] = current }
        var kept = grid.filter { $0.contains { $0 == nil } }; let n = height - kept.count
        while kept.count < height { kept.insert(Array(repeating: nil, count: width), at: 0) }
        grid = kept; lines += n; score += [0, 100, 300, 500, 800][n]; spawn(); return false
    }
    @discardableResult public func drop() -> Int { if gameOver { return 0 }; var n = 0; while down() { n += 1 }; return n }
}
