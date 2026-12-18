// Shopping cart with discount codes.
import Foundation

public enum CartError: Error, Equatable {
    case unknownSku(String)
    case notInCart(String)
    case invalidQuantity
    case invalidCode(String)
}

let discountCodes: [String: (kind: String, amount: Double)] = [
    "SAVE10": ("percent", 10),
    "FIVEOFF": ("fixed", 5.0),
]

public final class Cart {
    public private(set) var items: [String: Int] = [:]
    public private(set) var discountCode: String?

    public init() {}

    public func addItem(_ sku: String, _ quantity: Int = 1) throws {
        guard prices[sku] != nil else { throw CartError.unknownSku(sku) }
        guard quantity > 0 else { throw CartError.invalidQuantity }
        items[sku, default: 0] += quantity
    }

    public func removeItem(_ sku: String, _ quantity: Int = 1) throws {
        guard let have = items[sku] else { throw CartError.notInCart(sku) }
        guard quantity > 0, quantity <= have else { throw CartError.invalidQuantity }
        items[sku] = have == quantity ? nil : have - quantity
    }

    public func subtotal() -> Double {
        round2(items.reduce(0.0) { $0 + prices[$1.key]! * Double($1.value) })
    }

    public func applyDiscount(_ code: String) throws {
        guard discountCodes[code] != nil else { throw CartError.invalidCode(code) }
        discountCode = code
    }

    public func total() -> Double {
        var subtotal = subtotal()
        guard let code = discountCode, let discount = discountCodes[code] else { return subtotal }
        if discount.kind == "percent" {
            subtotal -= subtotal * discount.amount / 100
        } else {
            subtotal -= discount.amount
        }
        return round2(max(subtotal, 0))
    }

    public func totalWithTax(_ rate: Double) throws -> Double {
        guard rate >= 0 else { throw CartError.invalidQuantity }
        return round2(total() * (1 + rate))
    }
}

func round2(_ x: Double) -> Double { (x * 100).rounded() / 100 }
