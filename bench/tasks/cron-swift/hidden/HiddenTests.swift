import XCTest
@testable import CronKit

private let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
private func D(_ y: Int, _ mo: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0, _ ns: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi, second: s, nanosecond: ns))!
}
private let A = D(2026, 1, 15, 10, 30, 20, 5_000_000) // Thursday

final class HiddenTests: XCTestCase {
    func q(_ e: String, _ w: Date, _ a: Date = A, line: UInt = #line) { XCTAssertEqual(try? nextRun(e, after: a), w, e, line: line) }
    func raises(_ e: String, line: UInt = #line) { XCTAssertThrowsError(try nextRun(e, after: A), "'\(e)'", line: line) }
    func fast(_ body: () -> Void) { let t = Date(); body(); XCTAssertLessThan(Date().timeIntervalSince(t), 3) }

    func testEvery() { q("* * * * *", D(2026, 1, 15, 10, 31)) }
    func testStrict() { q("30 10 * * *", D(2026, 1, 16, 10, 30), D(2026, 1, 15, 10, 30)); q("30 10 * * *", D(2026, 1, 16, 10, 30)) }
    func testStep() { q("*/20 * * * *", D(2026, 1, 15, 10, 40)); q("5/20 * * * *", D(2026, 1, 15, 10, 45)); q("10-30/7 * * * *", D(2026, 1, 15, 11, 10)) }
    func testList() { q("0 8,12-14/2,23 * * *", D(2026, 1, 15, 12, 0)); q("0  9   * * *", D(2026, 1, 16, 9, 0)) }
    func testSunday() { q("0 0 * * 0", D(2026, 1, 18)); q("0 0 * * 7", D(2026, 1, 18)); q("0 0 * * 5-7", D(2026, 1, 16)); q("0 0 * * 6-7", D(2026, 1, 18), D(2026, 1, 17, 5)) }
    func testNames() { q("0 0 1 mar *", D(2026, 3, 1)); q("0 0 * * Mon-FRI", D(2026, 1, 19), D(2026, 1, 16, 3)); q("0 0 1 feb,JUN *", D(2026, 6, 1), D(2026, 2, 1)) }
    func testOr() { q("0 0 20 * MON", D(2026, 1, 19)); q("0 0 17 * MON", D(2026, 1, 17)) }
    func testAndWhenStar() { q("0 0 */10 * MON", D(2026, 5, 11)); q("0 0 13 * *", D(2026, 2, 13)) }
    func testMonthEnd() { q("0 0 31 * *", D(2026, 3, 31), D(2026, 1, 31)); q("59 23 31 12 *", D(2026, 12, 31, 23, 59)); q("* * * * *", D(2027, 1, 1), D(2026, 12, 31, 23, 59, 59)) }
    func testLeap() { fast { q("0 0 29 2 *", D(2028, 2, 29)); q("0 0 29 2 *", D(2104, 2, 29), D(2096, 2, 29)); q("0 0 29 2 */7", D(2032, 2, 29)) } }
    func testNever() { fast { for e in ["0 0 31 2 *", "0 0 30 feb *", "0 0 31 4,6,9,11 *"] { raises(e) } } }
    func testOrRescuesNever() { q("0 0 31 2 MON", D(2026, 2, 2)) }
    func testBad() { for e in ["", "* * * *", "* * * * * *", "60 * * * *", "* 24 * * *", "* * 0 * *", "* * 32 * *", "* * * 13 *", "* * * 0 *", "* * * * 8", "5-1 * * * *", "*/0 * * * *", "a * * * *", "1,,2 * * * *", "1- * * * *", "-5 * * * *", "*/ * * * *", "* * * foo *", "JAN * * * *", "1/2/3 * * * *"] { raises(e) } }
}
