import XCTest
@testable import Shop

final class HiddenTests: XCTestCase {
    func testPercentDiscount() throws { let c = Cart(); try c.addItem("cheese", 2); try c.applyDiscount("SAVE10"); XCTAssertEqual(c.total(), 14.04, accuracy: 1e-9) }
    func testFixedDiscountStillWorks() throws { let c = Cart(); try c.addItem("bread"); try c.applyDiscount("FIVEOFF"); XCTAssertEqual(c.total(), 0.0, accuracy: 1e-9) }
    func testRemoveToZeroDropsItem() throws { let c = Cart(); try c.addItem("wine", 3); try c.removeItem("wine", 3); XCTAssertEqual(c.items, [:]) }
    func testRemovePartial() throws { let c = Cart(); try c.addItem("wine", 3); try c.removeItem("wine", 1); XCTAssertEqual(c.items["wine"], 2) }
    func testRemoveTooManyRaisesAndKeepsCart() throws { let c = Cart(); try c.addItem("apple", 2); XCTAssertThrowsError(try c.removeItem("apple", 5)); XCTAssertEqual(c.items["apple"], 2) }
    func testTaxNoDiscount() throws { let c = Cart(); try c.addItem("wine"); XCTAssertEqual(try c.totalWithTax(0.21), 14.52, accuracy: 1e-9) }
    func testTaxAfterDiscount() throws { let c = Cart(); try c.addItem("wine", 2); try c.applyDiscount("SAVE10"); XCTAssertEqual(try c.totalWithTax(0.1), 23.76, accuracy: 1e-9) }
    func testTaxRoundsToCents() throws { let c = Cart(); try c.addItem("bread"); XCTAssertEqual(try c.totalWithTax(0.07), 2.41, accuracy: 1e-9) }
    func testTaxNegativeRateRaises() throws { let c = Cart(); try c.addItem("apple"); XCTAssertThrowsError(try c.totalWithTax(-0.1)) }
}
