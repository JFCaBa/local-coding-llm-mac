import XCTest
@testable import TetrisEngine

private func seq(_ s: String) -> () -> String { let a = Array(s).map(String.init); var i = 0; return { defer { i += 1 }; return a[i % a.count] } }
private func g(_ s: String, w: Int = 10, h: Int = 20) -> Tetris { Tetris(width: w, height: h, next: seq(s)) }
private func c(_ x: Tetris) -> String { x.cells().map { "\($0[0]),\($0[1])" }.sorted().joined(separator: " ") }
private func P(_ s: String) -> String { s.split(separator: " ").map(String.init).sorted().joined(separator: " ") }

final class HiddenTests: XCTestCase {
    func testSpawn() { XCTAssertEqual(c(g("I")), P("1,3 1,4 1,5 1,6")); XCTAssertEqual(c(g("O")), P("0,4 0,5 1,4 1,5")); XCTAssertEqual(c(g("T")), P("0,4 1,3 1,4 1,5")); XCTAssertEqual(c(g("L", w: 7)), P("0,4 1,2 1,3 1,4")) }
    func testInitialState() { let x = g("TJ"); XCTAssertEqual(x.current, "T"); XCTAssertEqual(x.score, 0); XCTAssertEqual(x.lines, 0); XCTAssertEqual(x.gameOver, false); XCTAssertEqual(x.grid.count, 20); XCTAssertTrue(x.grid.allSatisfy { r in r.count == 10 && r.allSatisfy { $0 == nil } }) }
    func testWalls() { let x = g("T"); var n = 0; while x.left() { n += 1 }; XCTAssertEqual(n, 3); XCTAssertEqual(c(x), P("0,1 1,0 1,1 1,2")); n = 0; while x.right() { n += 1 }; XCTAssertEqual(n, 7) }
    func testRotateClockwise() { let x = g("T"); XCTAssertEqual(x.rotate(), true); XCTAssertEqual(c(x), P("0,4 1,4 1,5 2,4")); let j = g("J"); j.rotate(); XCTAssertEqual(c(j), P("0,4 0,5 1,4 2,4")) }
    func testFourRotationsAreIdentity() { for k in "IOTSZJL" { let x = g(String(k)); let b = c(x); for _ in 0..<4 { XCTAssertEqual(x.rotate(), true) }; XCTAssertEqual(c(x), b) } }
    func testSamePieceTwiceSpawnsUnrotated() { let x = g("T"); let b = c(x); x.rotate(); x.drop(); XCTAssertEqual(c(x), b) }
    func testWallKickOrder() { let x = g("I"); x.rotate(); while x.left() {}; XCTAssertEqual(c(x), P("0,0 1,0 2,0 3,0")); XCTAssertEqual(x.rotate(), true); XCTAssertEqual(c(x), P("2,0 2,1 2,2 2,3")); let y = g("I"); y.rotate(); while y.right() {}; XCTAssertEqual(y.rotate(), true); XCTAssertEqual(c(y), P("2,6 2,7 2,8 2,9")) }
    func testRotateThatDoesNotFit() { let x = g("I", w: 4, h: 2); let b = c(x); XCTAssertEqual(x.rotate(), false); XCTAssertEqual(c(x), b) }
    func testDownAndLock() { let x = g("OT", h: 4); XCTAssertEqual(x.down(), true); XCTAssertEqual(x.down(), true); XCTAssertEqual(x.down(), false); XCTAssertEqual(x.grid[3][4], "O"); XCTAssertEqual(x.grid[2][5], "O"); XCTAssertEqual(x.current, "T") }
    func testDropDistance() { let x = g("IO"); XCTAssertEqual(x.drop(), 18); XCTAssertEqual(x.grid[19][3], "I"); XCTAssertEqual(x.drop(), 17) }
    func testSingleLine() { let x = g("I", w: 4); x.drop(); XCTAssertEqual(x.score, 100); XCTAssertEqual(x.lines, 1); XCTAssertTrue(x.grid.joined().allSatisfy { $0 == nil }) }
    func testDoubleLine() { let x = g("O", w: 4); while x.left() {}; x.drop(); while x.right() {}; x.drop(); XCTAssertEqual(x.score, 300); XCTAssertEqual(x.lines, 2) }
    func testTetris() { let x = g("I", w: 4); for i in 0..<4 { x.rotate(); if i % 2 == 1 { while x.right() {} } else { while x.left() {} }; if i == 2 { x.right() }; if i == 3 { x.left() }; x.drop() }; XCTAssertEqual(x.score, 800); XCTAssertEqual(x.lines, 4) }
    func testRowsAboveFall() { let x = g("TIO", w: 4, h: 8); x.drop(); x.drop(); XCTAssertEqual(x.lines, 1); XCTAssertEqual(x.grid[7].filter { $0 != nil }.count, 3); XCTAssertEqual(x.grid.count, 8) }
    func testGameOverFreezes() { let x = g("O", h: 4); x.drop(); x.drop(); XCTAssertEqual(x.gameOver, true); let s = x.grid; XCTAssertEqual([x.left(), x.right(), x.rotate(), x.down()], [false, false, false, false]); XCTAssertEqual(x.drop(), 0); XCTAssertEqual(x.grid, s) }
    func testRandomByDefault() { let x = Tetris(); XCTAssertTrue("IOTSZJL".contains(x.current)); let y = Tetris(width: 12); XCTAssertEqual(y.grid[0].count, 12) }
}
