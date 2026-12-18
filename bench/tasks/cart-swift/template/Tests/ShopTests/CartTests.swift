import XCTest
@testable import Shop

final class CartTests: XCTestCase {
    func testSubtotal() throws {
        let cart = Cart()
        try cart.addItem("apple", 4)
        try cart.addItem("bread")
        XCTAssertEqual(cart.subtotal(), 4.25, accuracy: 1e-9)
    }

    func testPercentDiscount() throws {
        let cart = Cart()
        try cart.addItem("wine", 2)
        try cart.applyDiscount("SAVE10")
        XCTAssertEqual(cart.total(), 21.6, accuracy: 1e-9)
    }

    func testFixedDiscount() throws {
        let cart = Cart()
        try cart.addItem("cheese")
        try cart.applyDiscount("FIVEOFF")
        XCTAssertEqual(cart.total(), 2.8, accuracy: 1e-9)
    }

    func testRemoveLastUnitDropsItem() throws {
        let cart = Cart()
        try cart.addItem("bread", 2)
        try cart.removeItem("bread", 2)
        XCTAssertNil(cart.items["bread"])
    }

    func testRemoveMoreThanInCart() throws {
        let cart = Cart()
        try cart.addItem("apple", 1)
        XCTAssertThrowsError(try cart.removeItem("apple", 3))
    }
}
