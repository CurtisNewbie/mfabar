import Foundation

enum ImportError: Error, Equatable {
    case unrecognised
    case hotp
    case invalidSecret
    case invalidDigits
    case invalidPeriod
    case unknownAlgorithm
    case missingName
    case emptyClipboard
    case noQRInImage
    case imageNotReadable
    case qrNotTOTP

    /// User-facing line for the sheet; it never carries a secret.
    var message: String {
        switch self {
        case .unrecognised: return "Paste an otpauth URI or a Base32 secret"
        case .hotp: return "HOTP entries are not supported"
        case .invalidSecret: return "The secret is not valid Base32"
        case .invalidDigits:
            return "Digits must be \(Entry.digitOptions.map(String.init).joined(separator: " or "))"
        case .invalidPeriod:
            return "Period must be \(Entry.periodRange.lowerBound) to \(Entry.periodRange.upperBound) seconds"
        case .unknownAlgorithm: return "Algorithm must be SHA1, SHA256 or SHA512"
        case .missingName: return "Enter a name"
        case .emptyClipboard: return "The clipboard holds no text or image"
        case .noQRInImage: return "The clipboard image holds no QR code"
        case .imageNotReadable: return "The clipboard image could not be read"
        case .qrNotTOTP: return "The QR code is not an otpauth TOTP URI"
        }
    }
}

/// The otpauth URI's fixed strings; other authenticators pin them, not this app.
enum Otpauth {
    static let scheme = "otpauth"
    static let uriPrefix = "otpauth://"
    static let hotp = "hotp"
    static let totp = "totp"
    static let secret = "secret"
    static let issuer = "issuer"
    static let digits = "digits"
    static let period = "period"
    static let algorithm = "algorithm"
}

/// What the sheet holds before an entry exists.
struct EntryDraft: Equatable {
    var name: String
    var secret: String
    var digits: Int = 6
    var period: Int = 30
    var algorithm: Algorithm = .sha1

    /// The draft the sheet's fields describe, or the refusal that keeps Save disabled.
    static func manual(name: String, secret: String, digits: Int, period: Int,
                       algorithm: Algorithm) -> Result<EntryDraft, ImportError> {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.missingName) }
        guard let normalized = Base32.normalize(secret) else { return .failure(.invalidSecret) }
        guard Entry.digitOptions.contains(digits) else { return .failure(.invalidDigits) }
        guard Entry.periodRange.contains(period) else { return .failure(.invalidPeriod) }
        return .success(EntryDraft(name: trimmed, secret: normalized, digits: digits,
                                   period: period, algorithm: algorithm))
    }

    func entry(id: String = UUID().uuidString.lowercased(),
               createdAt: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> Entry {
        Entry(id: id, name: name, secret: secret, digits: digits, period: period,
              algorithm: algorithm, createdAt: createdAt)
    }
}

extension EntryDraft: CustomStringConvertible {
    /// Names the draft without its secret: a printed failure detail never carries a seed.
    var description: String {
        "EntryDraft(name: \(name), digits: \(digits), period: \(period), "
            + "algorithm: \(algorithm.rawValue))"
    }
}

enum TextImport {
    static func parse(_ text: String) -> Result<EntryDraft, ImportError> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.emptyClipboard) }

        if let components = URLComponents(string: trimmed),
           components.scheme?.lowercased() == Otpauth.scheme {
            switch components.host?.lowercased() {
            case Otpauth.hotp: return .failure(.hotp)
            case Otpauth.totp: break
            default: return .failure(.unrecognised)
            }
            let label = String(components.path.drop(while: { $0 == "/" }))
            let items = components.queryItems ?? []
            func query(_ name: String) -> String? {
                items.first { $0.name.lowercased() == name }?.value
            }

            guard let rawSecret = query(Otpauth.secret),
                  let secret = Base32.normalize(rawSecret) else { return .failure(.invalidSecret) }

            let parts = label.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            let labelIssuer = parts.count == 2 ? String(parts[0]) : ""
            let account = parts.count == 2 ? String(parts[1]) : label
            let issuer = query(Otpauth.issuer).flatMap { $0.isEmpty ? nil : $0 } ?? labelIssuer
            let name = issuer.isEmpty ? account : "\(issuer):\(account)"

            var digits = 6
            if let raw = query(Otpauth.digits) {
                guard let value = Int(raw), Entry.digitOptions.contains(value) else {
                    return .failure(.invalidDigits)
                }
                digits = value
            }
            var period = 30
            if let raw = query(Otpauth.period) {
                guard let value = Int(raw), Entry.periodRange.contains(value) else {
                    return .failure(.invalidPeriod)
                }
                period = value
            }
            var algorithm = Algorithm.sha1
            if let raw = query(Otpauth.algorithm) {
                guard let value = Algorithm(rawValue: raw.uppercased()) else { return .failure(.unknownAlgorithm) }
                algorithm = value
            }
            return .success(EntryDraft(name: name, secret: secret, digits: digits,
                                       period: period, algorithm: algorithm))
        }

        if let normalized = Base32.normalize(trimmed) {
            return .success(EntryDraft(name: "", secret: normalized))
        }
        return .failure(.unrecognised)
    }
}