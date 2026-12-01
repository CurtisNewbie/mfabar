import Foundation

enum Base32 {
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

    /// Uppercase, unpadded form of a secret, or nil when the text is not RFC 4648 Base32.
    static func normalize(_ text: String) -> String? {
        let compact = text.filter { !$0.isWhitespace }.uppercased()
        let body = compact.firstIndex(of: "=").map { String(compact[..<$0]) } ?? compact
        if let firstPad = compact.firstIndex(of: "="),
           compact[firstPad...].contains(where: { $0 != "=" }) { return nil }

        guard !body.isEmpty,
              body.allSatisfy(alphabet.contains),
              [0, 2, 4, 5, 7].contains(body.count % 8) else { return nil }
        return body
    }

    static func decode(_ text: String) -> Data? {
        guard let normalized = normalize(text) else { return nil }
        var buffer: UInt32 = 0
        var bits = 0
        var bytes: [UInt8] = []
        for character in normalized {
            guard let value = alphabet.firstIndex(of: character) else { return nil }
            buffer = (buffer << 5) | UInt32(value)
            bits += 5
            if bits >= 8 {
                bits -= 8
                bytes.append(UInt8((buffer >> UInt32(bits)) & 0xFF))
            }
        }
        return Data(bytes)
    }
}