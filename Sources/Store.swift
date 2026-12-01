import Foundation

enum StoreError: Error, Equatable {
    case corrupt(String)
    case write(String)

    /// The user-facing line the popover's error state and the sheet show as-is.
    var line: String {
        switch self {
        case .corrupt(let line), .write(let line): return line
        }
    }
}

struct Store {
    static var defaultPath: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".mfabar/secrets.json")
    }

    private static let version = 1

    let path: URL
    private var unknownFields: [String: Any] = [:]
    private var corrupt = false

    init(path: URL = Store.defaultPath) {
        self.path = path
    }

    mutating func load() -> Result<[Entry], StoreError> {
        let result = readDocument()
        if case .failure = result { corrupt = true }
        return result
    }

    private mutating func readDocument() -> Result<[Entry], StoreError> {
        guard FileManager.default.fileExists(atPath: path.path) else { return .success([]) }
        guard let data = try? Data(contentsOf: path),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return .failure(.corrupt("\(path.lastPathComponent) is not readable JSON"))
        }

        if let raw = object["version"] {
            guard let version = Store.jsonInteger(raw), version == Int64(Store.version) else {
                return .failure(.corrupt("\(path.lastPathComponent) is not version \(Store.version)"))
            }
        }
        let rawEntries: [Any]
        if let entries = object["entries"] {
            guard let array = entries as? [Any] else {
                return .failure(.corrupt("\(path.lastPathComponent) has no entries array"))
            }
            rawEntries = array
        } else {
            rawEntries = []
        }

        var entries: [Entry] = []
        for raw in rawEntries {
            guard let parsed = Store.parse(raw as? [String: Any]) else {
                return .failure(.corrupt("\(path.lastPathComponent) holds an entry it cannot read"))
            }
            entries.append(parsed)
        }
        unknownFields = object.filter { $0.key != "version" && $0.key != "entries" }
        entries.sort(by: Entry.newestFirst)
        // A row is addressed by its id, so a repeated hand-edited id gets a fresh one.
        var seen: Set<String> = []
        for index in entries.indices {
            if seen.insert(entries[index].id).inserted { continue }
            let fresh = UUID().uuidString.lowercased()
            entries[index].id = fresh
            seen.insert(fresh)
        }
        return .success(entries)
    }

    func save(_ entries: [Entry]) -> Result<Void, StoreError> {
        guard !corrupt else {
            return .failure(.corrupt("\(path.lastPathComponent) did not parse; it is left untouched"))
        }
        let directory = path.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            // A directory that already existed keeps its mode unless it is set on every save.
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
            var document = unknownFields
            document["version"] = Store.version
            document["entries"] = entries.map(Store.encode)
            let data = try JSONSerialization.data(withJSONObject: document,
                                                  options: [.prettyPrinted, .sortedKeys])
            let temporary = directory.appendingPathComponent("\(path.lastPathComponent).\(UUID().uuidString).tmp")
            guard FileManager.default.createFile(atPath: temporary.path, contents: data,
                                                 attributes: [.posixPermissions: 0o600]) else {
                return .failure(.write("Could not write \(temporary.path)"))
            }
            guard rename(temporary.path, path.path) == 0 else {
                try? FileManager.default.removeItem(at: temporary)
                return .failure(.write("Could not replace \(path.path)"))
            }
            return .success(())
        } catch {
            return .failure(.write(error.localizedDescription))
        }
    }

    private static let knownEntryKeys: Set<String> = [
        "id", "name", "secret", "digits", "period", "algorithm", "createdAt",
    ]

    private static func parse(_ object: [String: Any]?) -> Entry? {
        guard let object,
              let name = (object["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty,
              let rawSecret = object["secret"] as? String,
              let secret = Base32.normalize(rawSecret) else { return nil }

        let now = Int64(Date().timeIntervalSince1970 * 1000)
        guard let rawDigits = integer(object, "digits", or: 6),
              let digits = Int(exactly: rawDigits), Entry.digitOptions.contains(digits),
              let rawPeriod = integer(object, "period", or: 30),
              let period = Int(exactly: rawPeriod), Entry.periodRange.contains(period),
              let createdAt = integer(object, "createdAt", or: now), createdAt >= 0 else { return nil }

        let algorithm: Algorithm
        if let raw = object["algorithm"] {
            guard let parsed = (raw as? String).flatMap(Algorithm.init(rawValue:)) else { return nil }
            algorithm = parsed
        } else {
            algorithm = .sha1
        }

        let id: String
        if let raw = object["id"] {
            guard let text = raw as? String else { return nil }
            id = text.isEmpty ? UUID().uuidString.lowercased() : text
        } else {
            id = UUID().uuidString.lowercased()
        }

        return Entry(id: id,
                     name: name,
                     secret: secret,
                     digits: digits,
                     period: period,
                     algorithm: algorithm,
                     createdAt: createdAt,
                     unknown: object.filter { !knownEntryKeys.contains($0.key) })
    }

    /// The field's value, `fallback` when the key is absent, or nil when it is present but not a
    /// JSON integer: a mistyped value is corrupt, never a default.
    private static func integer(_ object: [String: Any], _ key: String, or fallback: Int64) -> Int64? {
        guard let raw = object[key] else { return fallback }
        return jsonInteger(raw)
    }

    /// An integer JSON number only: no string, no bool, no real such as `1.0`.
    private static func jsonInteger(_ raw: Any) -> Int64? {
        guard let number = raw as? NSNumber,
              !CFNumberIsFloatType(number),
              CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        return number.int64Value
    }

    private static func encode(_ entry: Entry) -> [String: Any] {
        var object = entry.unknown
        object["id"] = entry.id
        object["name"] = entry.name
        object["secret"] = entry.secret
        object["digits"] = entry.digits
        object["period"] = entry.period
        object["algorithm"] = entry.algorithm.rawValue
        object["createdAt"] = entry.createdAt
        return object
    }
}