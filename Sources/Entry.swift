import Foundation

enum Algorithm: String, CaseIterable {
    case sha1 = "SHA1"
    case sha256 = "SHA256"
    case sha512 = "SHA512"
}

struct Entry: Identifiable {
    /// The supported code widths, and the modulus each truncation takes: ten to that width.
    static let codeModulus = [6: UInt32(1_000_000), 8: UInt32(100_000_000)]
    /// The code widths an entry may carry, in the order the picker offers them.
    static var digitOptions: [Int] { codeModulus.keys.sorted() }
    /// The periods, in seconds, an entry may carry.
    static let periodRange = 1...3600

    var id: String
    var name: String
    var secret: String
    var digits: Int = 6
    var period: Int = 30
    var algorithm: Algorithm = .sha1
    var createdAt: Int64 = 0
    /// Fields this app does not know, kept so a hand-edited file survives a write.
    var unknown: [String: Any] = [:]

    /// Breaks a creation-time tie by id, so the order is total and a launch never reshuffles it.
    static func newestFirst(_ a: Entry, _ b: Entry) -> Bool {
        a.createdAt == b.createdAt ? a.id > b.id : a.createdAt > b.createdAt
    }
}

extension Entry: CustomStringConvertible {
    /// Names the entry without its secret: a printed failure detail never carries a seed.
    var description: String {
        "Entry(id: \(id), name: \(name), digits: \(digits), period: \(period), "
            + "algorithm: \(algorithm.rawValue), createdAt: \(createdAt))"
    }
}