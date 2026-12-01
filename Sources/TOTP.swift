import CryptoKit
import Foundation

enum TOTP {
    /// The entry's code at an instant, or nil when the entry cannot generate one.
    static func code(for entry: Entry, at date: Date) -> String? {
        guard let key = Base32.decode(entry.secret),
              let modulus = Entry.codeModulus[entry.digits],
              Entry.periodRange.contains(entry.period) else { return nil }

        let message = Data(withUnsafeBytes(of: counter(for: entry, at: date).bigEndian) { Array($0) })
        let symmetricKey = SymmetricKey(data: key)
        let digest: [UInt8]
        switch entry.algorithm {
        case .sha1:
            digest = Array(HMAC<Insecure.SHA1>.authenticationCode(for: message, using: symmetricKey))
        case .sha256:
            digest = Array(HMAC<SHA256>.authenticationCode(for: message, using: symmetricKey))
        case .sha512:
            digest = Array(HMAC<SHA512>.authenticationCode(for: message, using: symmetricKey))
        }

        let offset = Int(digest[digest.count - 1] & 0x0F)
        let truncated = digest[offset..<offset + 4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) } & 0x7FFF_FFFF
        let value = truncated % modulus
        return String(format: "%0\(entry.digits)u", value)
    }

    /// Whole seconds the entry's current code stays valid, in `1...period`.
    static func secondsLeft(for entry: Entry, at date: Date) -> Int {
        guard Entry.periodRange.contains(entry.period) else { return 0 }
        let epoch = Int(date.timeIntervalSince1970.rounded(.down))
        return entry.period - epoch % entry.period
    }

    static func grouped(_ code: String) -> String {
        guard code.count % 2 == 0, code.count >= 2 else { return code }
        let half = code.count / 2
        return "\(code.prefix(half)) \(code.suffix(half))"
    }

    /// Dots in the display grouping for a code `digits` wide: `••• •••`, `•••• ••••`.
    static func masked(digits: Int) -> String {
        grouped(String(repeating: "•", count: digits))
    }

    private static func counter(for entry: Entry, at date: Date) -> UInt64 {
        UInt64(date.timeIntervalSince1970 / Double(entry.period))
    }
}