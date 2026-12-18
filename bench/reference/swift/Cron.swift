import Foundation

public struct CronError: Error { public let message: String }
private let months = Dictionary(uniqueKeysWithValues: "JAN FEB MAR APR MAY JUN JUL AUG SEP OCT NOV DEC".split(separator: " ").enumerated().map { (String($1), $0 + 1) })
private let days = Dictionary(uniqueKeysWithValues: "SUN MON TUE WED THU FRI SAT".split(separator: " ").enumerated().map { (String($1), $0) })

private func isNum(_ s: Substring) -> Bool { !s.isEmpty && s.allSatisfy { $0.isASCII && $0.isNumber } }

private func field(_ s: Substring, _ lo: Int, _ hi: Int, _ names: [String: Int] = [:]) throws -> Set<Int> {
    var out = Set<Int>()
    func v(_ x: Substring) throws -> Int {
        if let n = names[x.uppercased()] { return n }
        guard isNum(x), let n = Int(x), n >= lo, n <= hi else { throw CronError(message: String(x)) }
        return n
    }
    for e in s.split(separator: ",", omittingEmptySubsequences: false) {
        let parts = e.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        let b = parts[0]; let hasStep = parts.count > 1
        var step = 1
        if hasStep { guard isNum(parts[1]), let n = Int(parts[1]), n >= 1 else { throw CronError(message: String(e)) }; step = n }
        let a: Int, z: Int
        if b == "*" { a = lo; z = hi }
        else if b.contains("-") { let ab = b.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false); a = try v(ab[0]); z = try v(ab[1]) }
        else { a = try v(b); z = hasStep ? hi : a }
        guard a <= z else { throw CronError(message: String(e)) }
        for x in stride(from: a, through: z, by: step) { out.insert(x) }
    }
    return out
}

public func nextRun(_ expr: String, after: Date) throws -> Date {
    let p = expr.split(separator: " ")
    guard p.count == 5 else { throw CronError(message: expr) }
    let mi = try field(p[0], 0, 59), h = try field(p[1], 0, 23), d = try field(p[2], 1, 31), m = try field(p[3], 1, 12, months)
    let w = Set(try field(p[4], 0, 7, days).map { $0 % 7 })
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
    var comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: after)
    let t = cal.date(byAdding: .minute, value: 1, to: cal.date(from: comps)!)!
    comps = cal.dateComponents([.year, .month, .day], from: t)
    var day = cal.date(from: comps)!
    let or = p[2].first != "*" && p[4].first != "*"
    for _ in 0..<(366 * 41) {
        let dc = cal.dateComponents([.month, .day, .weekday], from: day)
        if m.contains(dc.month!) {
            let a = d.contains(dc.day!), b = w.contains(dc.weekday! - 1)
            if or ? (a || b) : (a && b) {
                for H in h.sorted() { for I in mi.sorted() { let c = day.addingTimeInterval(Double(H * 3600 + I * 60)); if c >= t { return c } } }
            }
        }
        day = cal.date(byAdding: .day, value: 1, to: day)!
    }
    throw CronError(message: "never")
}
