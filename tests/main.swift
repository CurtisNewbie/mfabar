import CoreGraphics
import CoreImage
import Foundation
import ImageIO

// The seam: every non-UI piece of logic, compiled with this file by test.sh. No failure detail may
// print a secret, so every model type prints without one.

var checks = 0
var failures = 0

func check(_ name: String, _ passed: Bool, _ detail: @autoclosure () -> String = "") {
    checks += 1
    if passed {
        print("PASS  \(name)")
    } else {
        failures += 1
        let note = detail()
        print("FAIL  \(name)\(note.isEmpty ? "" : " — \(note)")")
    }
}

let knownSecret = "JBSWY3DPEHPK3PXP"

check("an entry's printed form carries its id, never its secret",
      !"\(Entry(id: "id", name: "Work", secret: knownSecret))".contains(knownSecret))
check("a draft's printed form never carries its secret",
      !"\(EntryDraft(name: "Work", secret: knownSecret))".contains(knownSecret))

// MARK: - Base32

do {
    let rfcSecret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"

    check("Base32 normalises case, spaces and padding",
          Base32.normalize("gezd gnbv gy3t qojq gezd gnbv gy3t qojq====") == rfcSecret,
          "the normalised form differs from the RFC seed")
    check("Base32 normalising an already-normal secret is a no-op",
          Base32.normalize(rfcSecret) == rfcSecret,
          "normalising the RFC seed changed it")
    check("Base32 rejects a character outside the RFC 4648 alphabet",
          Base32.normalize("GEZD!NBVGY3TQOJQ") == nil)
    check("Base32 rejects padding in the middle",
          Base32.normalize("GE=ZDGNBV") == nil)
    check("Base32 rejects a length no padded encoding can have",
          Base32.normalize("GEZDGA") == nil)

    check("Base32 decodes the RFC 6238 SHA1 seed",
          Base32.decode("gezd gnbv gy3t qojq gezd gnbv gy3t qojq")
            .map { String(decoding: $0, as: UTF8.self) } == "12345678901234567890",
          "the decoded bytes are not the RFC seed")
    check("Base32 decoding rejects junk",
          Base32.decode("12345678") == nil)
}

// MARK: - TOTP (RFC 6238 vecdefs; expected values from the RFC and an independent HMAC script)
// The seam: an Entry and an instant in, the displayed code out.

do {
    let seeds = [
        Algorithm.sha1: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ",
        Algorithm.sha256: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZA====",
        Algorithm.sha512: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNA=",
    ]
    // RFC 6238 appendix B, eight digits.
    let vectors: [(t: TimeInterval, sha1: String, sha256: String, sha512: String)] = [
        (59, "94287082", "46119246", "90693936"),
        (1111111109, "07081804", "68084774", "25091201"),
        (1111111111, "14050471", "67062674", "99943326"),
        (1234567890, "89005924", "91819424", "93441116"),
        (2000000000, "69279037", "90698825", "38618901"),
        (20000000000, "65353130", "77737706", "47863826"),
    ]

    for algorithm in Algorithm.allCases {
        for (instant, expected) in [(59.0, vectors[0]), (1111111109.0, vectors[1]), (1234567890.0, vectors[3])] {
            let expectedCode: String
            switch algorithm {
            case .sha1: expectedCode = expected.sha1
            case .sha256: expectedCode = expected.sha256
            case .sha512: expectedCode = expected.sha512
            }
            let entry = Entry(id: "id", name: "n", secret: seeds[algorithm]!,
                              digits: 8, period: 30, algorithm: algorithm)
            let got = TOTP.code(for: entry, at: Date(timeIntervalSince1970: instant))
            check("TOTP RFC 6238 \(algorithm.rawValue) 8 digits at T=\(Int(instant))",
                  got == expectedCode,
                  "expected \(expectedCode), got \(got ?? "nil")")
        }
    }

    // Six digits are the same truncation modulo 10^6 (RFC 6238 values, last six digits).
    let sixDigits: [(t: TimeInterval, sha1: String, sha256: String, sha512: String)] = [
        (59, "287082", "119246", "693936"),
        (1111111109, "081804", "084774", "091201"),
        (1234567890, "005924", "819424", "441116"),
    ]
    for algorithm in Algorithm.allCases {
        for (instant, expected) in [(59.0, sixDigits[0]), (1111111109.0, sixDigits[1]), (1234567890.0, sixDigits[2])] {
            let expectedCode: String
            switch algorithm {
            case .sha1: expectedCode = expected.sha1
            case .sha256: expectedCode = expected.sha256
            case .sha512: expectedCode = expected.sha512
            }
            let entry = Entry(id: "id", name: "n", secret: seeds[algorithm]!,
                              digits: 6, period: 30, algorithm: algorithm)
            let got = TOTP.code(for: entry, at: Date(timeIntervalSince1970: instant))
            check("TOTP RFC 6238 \(algorithm.rawValue) 6 digits at T=\(Int(instant)), zero-padded",
                  got?.count == 6 && got == expectedCode,
                  "expected \"\(expectedCode)\", got \(got.map { "\"\($0)\"" } ?? "nil")")
        }
    }

    // Non-default period: HMAC-SHA1 over counter floor(1234567890 / 60), computed independently.
    let sixty = Entry(id: "id", name: "n", secret: seeds[.sha1]!,
                      digits: 8, period: 60, algorithm: .sha1)
    check("TOTP honours a non-default 60 s period at 8 digits",
          TOTP.code(for: sixty, at: Date(timeIntervalSince1970: 1234567890)) == "55713351",
          "got \(TOTP.code(for: sixty, at: Date(timeIntervalSince1970: 1234567890)) ?? "nil")")
    let sixtySix = Entry(id: "id", name: "n", secret: seeds[.sha1]!,
                         digits: 6, period: 60, algorithm: .sha1)
    check("TOTP honours a non-default 60 s period at 6 digits",
          TOTP.code(for: sixtySix, at: Date(timeIntervalSince1970: 59)) == "755224",
          "got \(TOTP.code(for: sixtySix, at: Date(timeIntervalSince1970: 59)) ?? "nil")")
    check("TOTP rolls over exactly at the period boundary",
          TOTP.code(for: sixty, at: Date(timeIntervalSince1970: 60)) == TOTP.code(for: sixty, at: Date(timeIntervalSince1970: 119))
            && TOTP.code(for: sixty, at: Date(timeIntervalSince1970: 119)) != TOTP.code(for: sixty, at: Date(timeIntervalSince1970: 120)))

    // What the row copies is this generated string, so it must be the bare digits already.
    let copied = TOTP.code(for: Entry(id: "id", name: "n", secret: seeds[.sha1]!,
                                      digits: 8, period: 30, algorithm: .sha1),
                           at: Date(timeIntervalSince1970: 59))
    check("a generated code is the bare digits: no separator, so the copy needs no stripping",
          copied == "94287082"
            && copied?.allSatisfy { $0.isNumber } == true
            && copied != TOTP.grouped("94287082"),
          "got \(copied ?? "nil")")

    let broken = Entry(id: "id", name: "n", secret: "not base32!", digits: 6, period: 30)
    check("TOTP fails on a secret that is not Base32",
          TOTP.code(for: broken, at: Date(timeIntervalSince1970: 59)) == nil)
}

// MARK: - Seconds left and display grouping
// The seam: an Entry or a code string in, what the row shows out.

do {
    func left(_ period: Int, _ second: TimeInterval) -> Int {
        TOTP.secondsLeft(for: Entry(id: "id", name: "n", secret: "GEZDGNBVGY3TQOJQ",
                                    period: period),
                         at: Date(timeIntervalSince1970: second))
    }

    check("seconds left is the full period at a boundary",
          left(30, 0) == 30, "got \(left(30, 0))")
    check("seconds left counts down inside the period",
          left(30, 1) == 29 && left(30, 29) == 1,
          "got \(left(30, 1)) and \(left(30, 29))")
    check("seconds left restarts at the next period boundary",
          left(30, 30) == 30 && left(30, 1234567890) == 30,
          "got \(left(30, 30)) and \(left(30, 1234567890))")
    check("seconds left follows a non-default 60 s period",
          left(60, 59) == 1 && left(60, 60) == 60,
          "got \(left(60, 59)) and \(left(60, 60))")
    check("seconds left never exceeds the period on a 1 s period",
          left(1, 1234567890) == 1, "got \(left(1, 1234567890))")

    check("a six-digit code displays as abc def",
          TOTP.grouped("123456") == "123 456", "got \"\(TOTP.grouped("123456"))\"")
    check("an eight-digit code displays as abcd efgh",
          TOTP.grouped("12345678") == "1234 5678", "got \"\(TOTP.grouped("12345678"))\"")
    check("grouping keeps a zero-padded code's leading zeros",
          TOTP.grouped("005924") == "005 924", "got \"\(TOTP.grouped("005924"))\"")
}

// MARK: - Masking
// The seam: a code width or a code string in, the masked string out.

do {
    check("a six-digit code masks as dots in the display grouping",
          TOTP.masked(digits: 6) == "••• •••", "got \"\(TOTP.masked(digits: 6))\"")
    check("an eight-digit code masks as dots in the display grouping",
          TOTP.masked(digits: 8) == "•••• ••••", "got \"\(TOTP.masked(digits: 8))\"")
}

// MARK: - Store
// The seam: a file path in, an entry list or a failure out; a list in, the file on disk out.

let tempRoot = URL(fileURLWithPath: NSTemporaryDirectory())
    .appendingPathComponent("mfabar-tests-\(UUID().uuidString)")
try? FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)

do {
    let directory = tempRoot.appendingPathComponent("store-a")
    let file = directory.appendingPathComponent("secrets.json")
    var store = Store(path: file)

    let missing = store.load()
    check("a store with no file loads as an empty list, not an error",
          (try? missing.get())?.isEmpty == true,
          "got \(missing)")

    let work = Entry(id: "0f8fad5b-d9cb-469f-a165-70867728950e", name: "Work",
                     secret: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ",
                     digits: 8, period: 60, algorithm: .sha256, createdAt: 1_700_000_000_000)
    let personal = Entry(id: "7c9e6679-7425-40de-944b-e07fc1f90ae7", name: "Personal",
                         secret: "JBSWY3DPEHPK3PXP", digits: 6, period: 30,
                         algorithm: .sha1, createdAt: 1_700_000_100_000)

    let saved = store.save([work, personal])
    check("save returns success", (try? saved.get()) != nil, "got \(saved)")
    check("save writes the file at its path",
          FileManager.default.fileExists(atPath: file.path))

    let fileMode = (try? FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions]) as? Int
    check("the secrets file is readable only by its owner (0600)",
          fileMode == 0o600, "got \(fileMode.map { String($0, radix: 8) } ?? "nil")")
    let dirMode = (try? FileManager.default.attributesOfItem(atPath: directory.path)[.posixPermissions]) as? Int
    check("the store directory is created owner-only (0700)",
          dirMode == 0o700, "got \(dirMode.map { String($0, radix: 8) } ?? "nil")")

    let siblings = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
    check("an atomic save leaves no temporary sibling behind",
          siblings == ["secrets.json"], "got \(siblings)")

    var reloaded = Store(path: file)
    let roundTrip = reloaded.load()
    let entries = (try? roundTrip.get()) ?? []
    check("a saved list loads back with every field intact",
          entries.count == 2
            && entries[0].id == personal.id && entries[0].name == "Personal"
            && entries[0].secret == personal.secret && entries[0].digits == 6
            && entries[0].period == 30 && entries[0].algorithm == .sha1
            && entries[0].createdAt == personal.createdAt
            && entries[1].id == work.id && entries[1].name == "Work"
            && entries[1].secret == work.secret && entries[1].digits == 8
            && entries[1].period == 60 && entries[1].algorithm == .sha256
            && entries[1].createdAt == work.createdAt,
          "got \(entries.map { "\($0.name)/\($0.digits)/\($0.period)/\($0.algorithm.rawValue)" })")

    check("the file is a version 1 object with an entries array",
          (String(data: (try? Data(contentsOf: file)) ?? Data(), encoding: .utf8) ?? "")
            .contains("\"version\" : 1"))
}

// MARK: - Store: corrupt input

do {
    func write(_ text: String, _ name: String) -> Store {
        let directory = tempRoot.appendingPathComponent(name).appendingPathComponent("nested")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("secrets.json")
        try? text.write(to: file, atomically: true, encoding: .utf8)
        return Store(path: file)
    }

    func isCorrupt(_ result: Result<[Entry], StoreError>) -> Bool {
        if case .failure(.corrupt) = result { return true }
        return false
    }

    var unparsable = write("{\"version\": 1, \"entries\": [", "corrupt-json")
    check("a file that is not JSON loads as a corrupt failure",
          isCorrupt(unparsable.load()))

    var notAnObject = write("[]", "corrupt-array")
    check("a JSON file that is not an object loads as corrupt",
          isCorrupt(notAnObject.load()))

    var unknownVersion = write(#"{"version": 2, "entries": []}"#, "corrupt-version")
    check("a version the app does not read loads as corrupt",
          isCorrupt(unknownVersion.load()))

    var missingName = write(
        #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "secret": "JBSWY3DPEHPK3PXP"}]}"#,
        "corrupt-name")
    check("an entry with no name loads as corrupt",
          isCorrupt(missingName.load()))

    var emptyName = write(
        #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "   ", "secret": "JBSWY3DPEHPK3PXP"}]}"#,
        "corrupt-empty-name")
    check("an entry whose name is only whitespace loads as corrupt",
          isCorrupt(emptyName.load()))

    var missingSecret = write(
        #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "A"}]}"#,
        "corrupt-secret")
    check("an entry with no secret loads as corrupt",
          isCorrupt(missingSecret.load()))

    var badSecret = write(
        #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "A", "secret": "not base32!"}]}"#,
        "corrupt-bad-secret")
    check("an entry whose secret is not Base32 loads as corrupt",
          isCorrupt(badSecret.load()))

    var stringVersion = write(#"{"version": "1", "entries": []}"#, "corrupt-version-string")
    check("a version that is a string loads as corrupt",
          isCorrupt(stringVersion.load()))

    var realVersion = write(#"{"version": 1.0, "entries": []}"#, "corrupt-version-real")
    check("a version written as a real number loads as corrupt",
          isCorrupt(realVersion.load()))

    var nonStringId = write(
        #"{"version": 1, "entries": [{"id": 5, "name": "A", "secret": "JBSWY3DPEHPK3PXP"}]}"#,
        "corrupt-id")
    check("an entry whose id is not a string loads as corrupt",
          isCorrupt(nonStringId.load()))

    var friendlyId = write(
        #"{"version": 1, "entries": [{"id": "work-mail", "name": "A", "secret": "JBSWY3DPEHPK3PXP"}]}"#,
        "friendly-id")
    let kept = (try? friendlyId.load().get()) ?? []
    check("an id that is any non-empty string is kept as written",
          kept.map(\.id) == ["work-mail"], "got \(kept.map(\.id))")

    var emptyId = write(
        #"{"version": 1, "entries": [{"id": "", "name": "A", "secret": "JBSWY3DPEHPK3PXP"}]}"#,
        "empty-id")
    let repaired = (try? emptyId.load().get()) ?? []
    check("an empty id is generated as a lowercase UUID",
          repaired.first.map { UUID(uuidString: $0.id) != nil && $0.id == $0.id.lowercased() } == true,
          "got \(repaired.map(\.id))")

    var repeatedId = write(
        """
        {"version": 1, "entries": [
          {"id": "shared", "name": "one", "secret": "JBSWY3DPEHPK3PXP", "createdAt": 1},
          {"id": "shared", "name": "two", "secret": "KRSXG5CTMVRXEZLU", "createdAt": 2}
        ]}
        """,
        "repeated-id")
    let distinct = (try? repeatedId.load().get()) ?? []
    let distinctIds = Set(distinct.map(\.id))
    check("a repeated id is replaced with a fresh one, so every row stays addressable",
          distinct.count == 2 && distinctIds.count == 2 && distinctIds.contains("shared")
            && distinctIds.contains { UUID(uuidString: $0) != nil && $0 == $0.lowercased() },
          "got \(distinct.map(\.id))")

    let corruptFile = missingSecret.path
    let before = try? Data(contentsOf: corruptFile)
    let refused = missingSecret.save([Entry(id: "b", name: "B", secret: "JBSWY3DPEHPK3PXP")])
    check("saving after a corrupt load is refused",
          (try? refused.get()) == nil, "got \(refused)")
    check("a refused save leaves the corrupt file untouched",
          (try? Data(contentsOf: corruptFile)) == before)
}

// MARK: - Store: defaults, ordering, unknown fields

do {
    func writeJSON(_ text: String, _ name: String) -> Store {
        let directory = tempRoot.appendingPathComponent(name).appendingPathComponent("nested")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("secrets.json")
        try? text.write(to: file, atomically: true, encoding: .utf8)
        return Store(path: file)
    }

    func isCorrupt(_ result: Result<[Entry], StoreError>) -> Bool {
        if case .failure(.corrupt) = result { return true }
        return false
    }

    let outOfDomain = [
        ("digits", "corrupt-digits", #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "A", "secret": "JBSWY3DPEHPK3PXP", "digits": 7}]}"#),
        ("period", "corrupt-period", #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "A", "secret": "JBSWY3DPEHPK3PXP", "period": 0}]}"#),
        ("period over 3600", "corrupt-period-high", #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "A", "secret": "JBSWY3DPEHPK3PXP", "period": 3601}]}"#),
        ("algorithm", "corrupt-algorithm", #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "A", "secret": "JBSWY3DPEHPK3PXP", "algorithm": "MD5"}]}"#),
    ]
    for (label, name, json) in outOfDomain {
        var store = writeJSON(json, name)
        check("an entry with an out-of-domain \(label) loads as corrupt",
              isCorrupt(store.load()))
    }

    let mistyped = [
        ("digits", "corrupt-digits-string", #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "A", "secret": "JBSWY3DPEHPK3PXP", "digits": "7"}]}"#),
        ("period", "corrupt-period-string", #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "A", "secret": "JBSWY3DPEHPK3PXP", "period": "60"}]}"#),
        ("createdAt", "corrupt-createdAt-string", #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "A", "secret": "JBSWY3DPEHPK3PXP", "createdAt": "x"}]}"#),
    ]
    for (label, name, json) in mistyped {
        var store = writeJSON(json, name)
        check("an entry whose \(label) is present but of the wrong type loads as corrupt",
              isCorrupt(store.load()))
    }

    var negativeCreatedAt = writeJSON(
        #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "A", "secret": "JBSWY3DPEHPK3PXP", "createdAt": -1}]}"#,
        "corrupt-createdAt-negative")
    check("an entry whose createdAt is before the epoch loads as corrupt",
          isCorrupt(negativeCreatedAt.load()))

    let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
    var defaults = writeJSON(
        #"{"entries": [{"name": "Mail", "secret": "jbswy3dpehpk3pxp"}]}"#,
        "defaults")
    let defaulted = (try? defaults.load().get()) ?? []
    check("missing optional fields fall back to their defaults",
          defaulted.count == 1
            && defaulted[0].digits == 6 && defaulted[0].period == 30
            && defaulted[0].algorithm == .sha1,
          "got \(defaulted.map { "\($0.digits)/\($0.period)/\($0.algorithm.rawValue)" })")
    check("a hand-edited secret is normalised at load",
          defaulted.first?.secret == "JBSWY3DPEHPK3PXP",
          "entry 0 has the wrong secret")
    check("a missing id is generated as a lowercase UUID",
          defaulted.first.map { UUID(uuidString: $0.id) != nil && $0.id == $0.id.lowercased() } == true,
          "got \(defaulted.first?.id ?? "nil")")
    check("a missing createdAt is stamped with the current time",
          defaulted.first.map { abs($0.createdAt - nowMs) < 60_000 } == true,
          "got \(defaulted.first?.createdAt ?? -1) against \(nowMs)")

    var nonDefault = writeJSON(
        #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "Bank", "secret": "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZA====", "digits": 8, "period": 60, "algorithm": "SHA256", "createdAt": 5}]}"#,
        "non-default")
    let bank = (try? nonDefault.load().get()) ?? []
    // Independent HMAC: SHA256, 32-byte seed, counter 0 (T=59 with a 60 s period), 8 digits.
    check("stored digits, period and algorithm drive generation",
          bank.first.flatMap { TOTP.code(for: $0, at: Date(timeIntervalSince1970: 59)) } == "18920136",
          "got \(bank.first.flatMap { TOTP.code(for: $0, at: Date(timeIntervalSince1970: 59)) } ?? "nil")")

    var scrambled = writeJSON(
        """
        {"version": 1, "entries": [
          {"id": "00000000-0000-0000-0000-00000000000a", "name": "old", "secret": "JBSWY3DPEHPK3PXP", "createdAt": 1000},
          {"id": "00000000-0000-0000-0000-00000000000b", "name": "new", "secret": "KRSXG5CTMVRXEZLU", "createdAt": 3000},
          {"id": "00000000-0000-0000-0000-00000000000c", "name": "tie-b", "secret": "MZXW6YTBOI======", "createdAt": 2000},
          {"id": "00000000-0000-0000-0000-00000000000d", "name": "tie-a", "secret": "NBSWY3DPEB3W64TMMQ======", "createdAt": 2000}
        ]}
        """,
        "ordering")
    let ordered = ((try? scrambled.load().get()) ?? []).map(\.name)
    check("loading orders entries by createdAt descending, then id descending",
          ordered == ["new", "tie-a", "tie-b", "old"], "got \(ordered)")

    var withExtras = writeJSON(
        #"{"version": 1, "exportedAt": 123, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "Mail", "secret": "JBSWY3DPEHPK3PXP", "remark": "hand edited", "issuer": "ACME"}]}"#,
        "extras")
    let extras = (try? withExtras.load().get()) ?? []
    let saved = withExtras.save(extras)
    check("re-saving a hand-edited file succeeds", (try? saved.get()) != nil, "got \(saved)")

    let document = (try? JSONSerialization.jsonObject(with: Data(contentsOf: withExtras.path))) as? [String: Any]
    let entryObject = (document?["entries"] as? [[String: Any]])?.first
    check("unknown entry fields survive the next write",
          entryObject?["remark"] as? String == "hand edited"
            && entryObject?["issuer"] as? String == "ACME",
          "got the entry's keys \(entryObject.map { $0.keys.sorted() } ?? [])")
    check("unknown top-level fields survive the next write",
          document?["exportedAt"] as? Int == 123,
          "got the document's keys \(document.map { $0.keys.sorted() } ?? [])")
}

// MARK: - Store: directory mode
// The seam: a save into a directory that already exists, the directory's mode out.

do {
    let directory = tempRoot.appendingPathComponent("loose")
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                             attributes: [.posixPermissions: 0o755])
    let file = directory.appendingPathComponent("secrets.json")
    let saved = Store(path: file).save([Entry(id: "7c9e6679-7425-40de-944b-e07fc1f90ae7",
                                              name: "A", secret: "JBSWY3DPEHPK3PXP")])
    check("a save into an existing directory reports no error", (try? saved.get()) != nil, "got \(saved)")
    let mode = (try? FileManager.default.attributesOfItem(atPath: directory.path)[.posixPermissions]) as? Int
    check("a save tightens a store directory that already existed to 0700",
          mode == 0o700, "got \(mode.map { String($0, radix: 8) } ?? "nil")")
}

// MARK: - Text import
// The seam: clipboard text in, an entry draft or a refusal out.

do {
    check("an otpauth URI with no parameters fills 6 digits, 30 seconds and SHA1",
          (try? TextImport.parse("otpauth://totp/ACME:alice?secret=JBSWY3DPEHPK3PXP").get())
            == EntryDraft(name: "ACME:alice", secret: "JBSWY3DPEHPK3PXP"),
          "got \(String(describing: try? TextImport.parse("otpauth://totp/ACME:alice?secret=JBSWY3DPEHPK3PXP").get()))")

    check("a bare Base32 secret fills only the secret, normalised to uppercase without padding",
          (try? TextImport.parse("  jbswy3dpehpk3pxp====  ").get())
            == EntryDraft(name: "", secret: "JBSWY3DPEHPK3PXP"),
          "got \(String(describing: try? TextImport.parse("  jbswy3dpehpk3pxp====  ").get()))")
}

do {
    let full = "otpauth://totp/ACME:alice?secret=JBSWY3DPEHPK3PXP&digits=8&period=60&algorithm=SHA256"
    check("an otpauth URI carries its non-default digits, period and algorithm",
          (try? TextImport.parse(full).get())
            == EntryDraft(name: "ACME:alice", secret: "JBSWY3DPEHPK3PXP",
                          digits: 8, period: 60, algorithm: .sha256),
          "got \(String(describing: try? TextImport.parse(full).get()))")

    let partial = "otpauth://totp/ACME:alice?secret=JBSWY3DPEHPK3PXP&digits=8"
    check("a parameter the URI omits keeps its default",
          (try? TextImport.parse(partial).get())
            == EntryDraft(name: "ACME:alice", secret: "JBSWY3DPEHPK3PXP", digits: 8),
          "got \(String(describing: try? TextImport.parse(partial).get()))")

    let overridden = "otpauth://totp/Old:alice?secret=JBSWY3DPEHPK3PXP&issuer=New"
    check("the issuer query parameter overrides the label prefix",
          (try? TextImport.parse(overridden).get())?.name == "New:alice",
          "got \(String(describing: try? TextImport.parse(overridden).get()))")

    let encoded = "otpauth://totp/ACME%20Corp:alice%40example.com?secret=JBSWY3DPEHPK3PXP"
    check("percent-encoded label parts are decoded",
          (try? TextImport.parse(encoded).get())?.name == "ACME Corp:alice@example.com",
          "got \(String(describing: try? TextImport.parse(encoded).get()))")

    let encodedIssuer = "otpauth://totp/Old:alice?secret=JBSWY3DPEHPK3PXP&issuer=ACME%20Corp"
    check("a percent-encoded issuer is decoded",
          (try? TextImport.parse(encodedIssuer).get())?.name == "ACME Corp:alice",
          "got \(String(describing: try? TextImport.parse(encodedIssuer).get()))")

    let colonHeavy = "otpauth://totp/ACME:alice:bob?secret=JBSWY3DPEHPK3PXP"
    check("the colon splits only at the first colon",
          (try? TextImport.parse(colonHeavy).get())?.name == "ACME:alice:bob",
          "got \(String(describing: try? TextImport.parse(colonHeavy).get()))")

    let bareLabel = "otpauth://totp/alice?secret=JBSWY3DPEHPK3PXP"
    check("a label with no issuer prefix is the whole name",
          (try? TextImport.parse(bareLabel).get())?.name == "alice",
          "got \(String(describing: try? TextImport.parse(bareLabel).get()))")
}

do {
    func refusal(_ text: String) -> ImportError? {
        if case .failure(let error) = TextImport.parse(text) { return error }
        return nil
    }

    check("an HOTP URI is refused as HOTP",
          refusal("otpauth://hotp/ACME:alice?secret=JBSWY3DPEHPK3PXP&counter=1") == .hotp,
          "got \(String(describing: refusal("otpauth://hotp/ACME:alice?secret=JBSWY3DPEHPK3PXP&counter=1")))")
    check("an otpauth URI that is not TOTP is refused as unrecognised",
          refusal("otpauth://steam/ACME:alice?secret=JBSWY3DPEHPK3PXP") == .unrecognised)
    check("an otpauth URI with an invalid secret is refused",
          refusal("otpauth://totp/ACME:alice?secret=notbase32!") == .invalidSecret)
    check("an otpauth URI with no secret is refused",
          refusal("otpauth://totp/ACME:alice") == .invalidSecret)
    check("digits outside 6 and 8 are refused",
          refusal("otpauth://totp/ACME:alice?secret=JBSWY3DPEHPK3PXP&digits=7") == .invalidDigits,
          "got \(String(describing: refusal("otpauth://totp/ACME:alice?secret=JBSWY3DPEHPK3PXP&digits=7")))")
    check("non-numeric digits are refused",
          refusal("otpauth://totp/ACME:alice?secret=JBSWY3DPEHPK3PXP&digits=six") == .invalidDigits)
    check("a period of 0 is refused",
          refusal("otpauth://totp/ACME:alice?secret=JBSWY3DPEHPK3PXP&period=0") == .invalidPeriod)
    check("a period over 3600 is refused",
          refusal("otpauth://totp/ACME:alice?secret=JBSWY3DPEHPK3PXP&period=3601") == .invalidPeriod)
    check("an unknown algorithm is refused",
          refusal("otpauth://totp/ACME:alice?secret=JBSWY3DPEHPK3PXP&algorithm=MD5") == .unknownAlgorithm)
    check("an empty clipboard is refused as empty",
          refusal("") == .emptyClipboard && refusal("   \n ") == .emptyClipboard)
    check("text that is neither an otpauth URI nor a Base32 secret is refused",
          refusal("this is not a secret!") == .unrecognised,
          "got \(String(describing: refusal("this is not a secret!")))")
    check("a URL that is not otpauth is not read as a bare secret",
          refusal("https://example.com/setup?secret=JBSWY3DPEHPK3PXP") == .unrecognised)

    let refusals: [ImportError] = [.hotp, .invalidSecret, .invalidDigits, .invalidPeriod,
                                   .unknownAlgorithm, .unrecognised, .missingName, .emptyClipboard,
                                   .noQRInImage, .imageNotReadable, .qrNotTOTP]
    check("every refusal carries a message that names no secret",
          refusals.allSatisfy { !$0.message.isEmpty && !$0.message.contains("JBSWY3DPEHPK3PXP") },
          "got \(refusals.map(\.message))")
    check("the HOTP refusal line says HOTP",
          ImportError.hotp.message.contains("HOTP"),
          "got \"\(ImportError.hotp.message)\"")
    check("the empty clipboard refusal names both the text and the image it lacked",
          ImportError.emptyClipboard.message == "The clipboard holds no text or image",
          "got \"\(ImportError.emptyClipboard.message)\"")
    check("an unreadable image is refused apart from an image that holds no QR",
          ImportError.imageNotReadable.message != ImportError.noQRInImage.message,
          "both read \"\(ImportError.noQRInImage.message)\"")
}

// MARK: - QR import
// The seam: a decoded QR payload in, an entry draft or a refusal out; PNG bytes in, the payload out.

do {
    func refusal(_ payload: String) -> ImportError? {
        if case .failure(let error) = QRImport.parse(payload) { return error }
        return nil
    }

    let uri = "otpauth://totp/ACME:alice?secret=JBSWY3DPEHPK3PXP&digits=8&period=60&algorithm=SHA256"
    check("a QR payload carrying an otpauth TOTP URI fills the form exactly as a text paste does",
          (try? QRImport.parse(uri).get()) == (try? TextImport.parse(uri).get()),
          "got \(String(describing: try? QRImport.parse(uri).get()))")

    check("a decoded payload that is not an otpauth URI is refused as a non-TOTP QR",
          refusal("JBSWY3DPEHPK3PXP") == .qrNotTOTP,
          "got \(String(describing: refusal("JBSWY3DPEHPK3PXP")))")
    check("an otpauth URI that is not TOTP is refused as a non-TOTP QR",
          refusal("otpauth://steam/ACME:alice?secret=JBSWY3DPEHPK3PXP") == .qrNotTOTP,
          "got \(String(describing: refusal("otpauth://steam/ACME:alice?secret=JBSWY3DPEHPK3PXP")))")
    check("an HOTP payload is refused as HOTP, never as a non-TOTP QR",
          refusal("otpauth://hotp/ACME:alice?secret=JBSWY3DPEHPK3PXP&counter=1") == .hotp,
          "got \(String(describing: refusal("otpauth://hotp/ACME:alice?secret=JBSWY3DPEHPK3PXP&counter=1")))")
    check("a TOTP URI with an invalid secret is still refused as an invalid secret",
          refusal("otpauth://totp/ACME:alice?secret=notbase32!") == .invalidSecret)
}

do {
    // Fixtures are generated with CoreImage's CIQRCodeGenerator, written as PNG, read back as an image.
    func qrImage(_ payload: String) -> CGImage? {
        let filter = CIFilter(name: "CIQRCodeGenerator")
        filter?.setValue(Data(payload.utf8), forKey: "inputMessage")
        filter?.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter?.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        return CIContext().createCGImage(scaled, from: scaled.extent)
    }

    func blankImage() -> CGImage? {
        let extent = CGRect(x: 0, y: 0, width: 200, height: 200)
        return CIContext().createCGImage(CIImage(color: .white).cropped(to: extent), from: extent)
    }

    func writePNG(_ image: CGImage, _ name: String) -> URL? {
        let url = tempRoot.appendingPathComponent("\(name).png")
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return url
    }

    func readPNG(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    let uri = "otpauth://totp/ACME:alice?secret=JBSWY3DPEHPK3PXP&digits=8&period=60&algorithm=SHA256"
    let totpURL = qrImage(uri).flatMap { writePNG($0, "qr-totp") }
    let decoded = totpURL.flatMap(readPNG).flatMap { try? QRImport.payload(in: $0).get() }
    check("a PNG holding a TOTP QR decodes to its otpauth URI",
          decoded == uri, "got \(decoded.map { "a different payload of \($0.count) characters" } ?? "nil")")
    check("the payload decoded from a PNG parses into the URI's draft",
          (try? QRImport.parse(decoded ?? "").get())
            == EntryDraft(name: "ACME:alice", secret: "JBSWY3DPEHPK3PXP",
                          digits: 8, period: 60, algorithm: .sha256),
          "got \(String(describing: decoded.flatMap { try? QRImport.parse($0).get() }))")

    let blankURL = blankImage().flatMap { writePNG($0, "qr-blank") }
    let blankDecoded = blankURL.flatMap(readPNG).map(QRImport.payload(in:))
    let blankNote = blankDecoded.flatMap { try? $0.get() }
        .map { "a payload of \($0.count) characters" } ?? "nil"
    check("an image holding no QR is refused as holding no QR",
          blankURL.flatMap(readPNG) != nil && blankDecoded == .failure(.noQRInImage),
          "got \(blankNote)")

    let otherURL = qrImage("JBSWY3DPEHPK3PXP").flatMap { writePNG($0, "qr-bare-secret") }
    let otherDecoded = otherURL.flatMap(readPNG).flatMap { try? QRImport.payload(in: $0).get() }
    check("a QR holding a non-TOTP payload decodes and is then refused as a non-TOTP QR",
          otherDecoded == "JBSWY3DPEHPK3PXP"
            && { if case .failure(.qrNotTOTP) = QRImport.parse(otherDecoded ?? "") { return true }
                 return false }(),
          "the decoded payload is not the bare-secret fixture")
}

// MARK: - Manual entry: validation and duplicate secrets
// The seam: the sheet's fields in, a draft or the refusal that keeps Save disabled.

do {
    check("a valid manual entry trims its name and normalises its secret",
          (try? EntryDraft.manual(name: "  Work ", secret: "jbswy3dpehpk3pxp",
                                  digits: 6, period: 30, algorithm: .sha1).get())
            == EntryDraft(name: "Work", secret: "JBSWY3DPEHPK3PXP"),
          "got \(String(describing: try? EntryDraft.manual(name: "  Work ", secret: "jbswy3dpehpk3pxp", digits: 6, period: 30, algorithm: .sha1).get()))")
    check("a manual entry with no name is refused",
          (try? EntryDraft.manual(name: "   ", secret: "JBSWY3DPEHPK3PXP",
                                  digits: 6, period: 30, algorithm: .sha1).get()) == nil)
    check("a manual entry with an invalid secret is refused",
          (try? EntryDraft.manual(name: "Work", secret: "notbase32!",
                                  digits: 6, period: 30, algorithm: .sha1).get()) == nil)
    check("a manual entry with digits outside 6 and 8 is refused",
          (try? EntryDraft.manual(name: "Work", secret: "JBSWY3DPEHPK3PXP",
                                  digits: 7, period: 30, algorithm: .sha1).get()) == nil)
    check("a manual entry with a period outside 1 to 3600 is refused",
          (try? EntryDraft.manual(name: "Work", secret: "JBSWY3DPEHPK3PXP",
                                  digits: 6, period: 0, algorithm: .sha1).get()) == nil
            && (try? EntryDraft.manual(name: "Work", secret: "JBSWY3DPEHPK3PXP",
                                       digits: 6, period: 3601, algorithm: .sha1).get()) == nil)

    let stored = [
        Entry(id: "0f8fad5b-d9cb-469f-a165-70867728950e", name: "Work", secret: "GEZDGNBVGY3TQOJQ"),
        Entry(id: "7c9e6679-7425-40de-944b-e07fc1f90ae7", name: "Personal",
              secret: "JBSWY3DPEHPK3PXP", digits: 8, period: 60, algorithm: .sha256),
    ]
    // The duplicate lookup lives on the model, so the file is the only way in.
    let storedFile = tempRoot.appendingPathComponent("duplicate/nested/secrets.json")
    _ = Store(path: storedFile).save(stored)
    let storedModel = AppModel(store: Store(path: storedFile))
    check("a secret already stored is found under any case and padding",
          storedModel.duplicate(of: "jbswy3dpehpk3pxp====")?.name == "Personal",
          "got \(String(describing: storedModel.duplicate(of: "jbswy3dpehpk3pxp====")?.name))")
    check("a secret not stored is not a duplicate",
          storedModel.duplicate(of: "KRSXG5CTMVRXEZLU") == nil)
    check("duplicate detection ignores a secret that is not Base32",
          storedModel.duplicate(of: "notbase32!") == nil)
    let existing = storedModel.entries.first { $0.name == "Personal" }
    check("the duplicate line names the existing entry and never its secret",
          existing.map { AppModel.duplicateLine($0) == "Secret already stored as Personal"
                          && !AppModel.duplicateLine($0).contains("JBSWY3DPEHPK3PXP") } == true,
          "got \(existing.map { AppModel.duplicateLine($0) } ?? "nil")")

    let inserted = (stored + [EntryDraft(name: "New", secret: "KRSXG5CTMVRXEZLU")
        .entry(id: "5b0a5c7e-2f7e-4c4b-9c31-9a2f1f0f6e5d", createdAt: 9_999)])
        .sorted(by: Entry.newestFirst)
    check("a new entry sorts to the top of the list",
          inserted.first?.name == "New", "got \(inserted.map(\.name))")

    let draft = (try? EntryDraft.manual(name: "Work", secret: "gezd gnbv gy3t qojq", digits: 8,
                                       period: 60, algorithm: .sha512).get())
        ?? EntryDraft(name: "", secret: "")
    let stored2 = draft.entry(id: "id", createdAt: 5)
    check("a draft's entry carries its normalised secret and parameters",
          stored2.name == "Work" && stored2.id == "id" && stored2.secret == "GEZDGNBVGY3TQOJQ"
            && stored2.digits == 8 && stored2.period == 60 && stored2.algorithm == .sha512
            && stored2.createdAt == 5,
          "got \(stored2)")
}

// MARK: - App model: adding an entry
// The seam: a draft into the model, the published list and the file on disk out.

do {
    let file = tempRoot.appendingPathComponent("model/nested/secrets.json")
    let model = AppModel(store: Store(path: file))
    let draft = (try? EntryDraft.manual(name: "Work", secret: "jbswy3dpehpk3pxp",
                                        digits: 6, period: 30, algorithm: .sha1).get())
        ?? EntryDraft(name: "", secret: "")

    let firstError = model.add(draft)
    check("adding an entry reports no error", firstError == nil,
          "got \(String(describing: firstError))")
    check("the added entry is first in the list without a reload",
          model.entries.map(\.name) == ["Work"], "got \(model.entries.map(\.name))")

    var reader = Store(path: file)
    let reloaded = (try? reader.load().get()) ?? []
    check("the added entry is in the written file",
          reloaded.count == 1 && reloaded[0].name == "Work"
            && reloaded[0].secret == "JBSWY3DPEHPK3PXP",
          "got \(reloaded)")

    let duplicate = (try? EntryDraft.manual(name: "Personal", secret: "JBSWY3DPEHPK3PXP",
                                            digits: 8, period: 60, algorithm: .sha256).get())
        ?? EntryDraft(name: "", secret: "")
    let refusal = model.add(duplicate)
    check("a duplicate secret is refused by the existing entry's name",
          refusal == "Secret already stored as Work", "got \(String(describing: refusal))")
    check("a refused add leaves the list unchanged",
          model.entries.map(\.name) == ["Work"], "got \(model.entries.map(\.name))")
    var afterRefusal = Store(path: file)
    check("a refused add leaves the file unchanged",
          ((try? afterRefusal.load().get()) ?? []).count == 1)
}

// MARK: - App model: renaming an entry
// The seam: an entry's id and a name into the model, the published list and the file on disk out.

do {
    let file = tempRoot.appendingPathComponent("rename/nested/secrets.json")
    let personal = Entry(id: "7c9e6679-7425-40de-944b-e07fc1f90ae7", name: "Personal",
                         secret: "JBSWY3DPEHPK3PXP", digits: 6, period: 30,
                         algorithm: .sha1, createdAt: 1_700_000_100_000)
    let work = Entry(id: "0f8fad5b-d9cb-469f-a165-70867728950e", name: "Work",
                     secret: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ", digits: 8, period: 60,
                     algorithm: .sha256, createdAt: 1_700_000_000_000)
    _ = Store(path: file).save([personal, work])
    let model = AppModel(store: Store(path: file))
    check("the model loads the two entries newest first",
          model.entries.map(\.name) == ["Personal", "Work"],
          "got \(model.entries.map(\.name))")

    let blank = model.rename(work.id, to: "   ")
    check("renaming to a blank name is refused and changes nothing",
          blank == ImportError.missingName.message && model.entries.map(\.name) == ["Personal", "Work"],
          "got \(String(describing: blank)) and \(model.entries.map(\.name))")

    let renameError = model.rename(work.id, to: "  Office  ")
    check("renaming an entry reports no error", renameError == nil,
          "got \(String(describing: renameError))")
    check("a renamed entry keeps its position in the list",
          model.entries.map(\.name) == ["Personal", "Office"],
          "got \(model.entries.map(\.name))")
    let renamed = model.entries.first { $0.id == work.id }
    check("a rename changes only the name",
          model.entries.count == 2 && renamed?.name == "Office" && renamed?.secret == work.secret
            && renamed?.digits == 8 && renamed?.period == 60
            && renamed?.algorithm == .sha256 && renamed?.createdAt == work.createdAt,
          "got \(String(describing: renamed))")

    var reader = Store(path: file)
    let reloaded = (try? reader.load().get()) ?? []
    check("a rename is written to the file, leaving the other entry alone",
          reloaded.count == 2 && reloaded.map(\.name) == ["Personal", "Office"]
            && reloaded.first { $0.id == work.id }?.secret == work.secret
            && reloaded.first { $0.id == work.id }?.period == 60,
          "got \(reloaded.map { "\($0.name)/\($0.period)" })")

    let raw = String(data: (try? Data(contentsOf: file)) ?? Data(), encoding: .utf8) ?? ""
    check("the file on disk carries the new name", raw.contains("\"Office\""),
          "the written file does not carry the new name")
}

// MARK: - App model: deleting an entry
// The seam: an entry's id into the model, the published list and the file on disk out.

do {
    let file = tempRoot.appendingPathComponent("delete/nested/secrets.json")
    let personal = Entry(id: "7c9e6679-7425-40de-944b-e07fc1f90ae7", name: "Personal",
                         secret: "JBSWY3DPEHPK3PXP", digits: 6, period: 30,
                         algorithm: .sha1, createdAt: 1_700_000_100_000)
    let work = Entry(id: "0f8fad5b-d9cb-469f-a165-70867728950e", name: "Work",
                     secret: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ", digits: 8, period: 60,
                     algorithm: .sha256, createdAt: 1_700_000_000_000)
    _ = Store(path: file).save([personal, work])
    let model = AppModel(store: Store(path: file))

    let deleteError = model.delete(work.id)
    check("deleting an entry reports no error", deleteError == nil,
          "got \(String(describing: deleteError))")
    check("a deleted entry is gone from the list and the rest keep their order",
          model.entries.map(\.name) == ["Personal"], "got \(model.entries.map(\.name))")

    var reader = Store(path: file)
    let reloaded = (try? reader.load().get()) ?? []
    check("a delete is written to the file, leaving the other entry intact",
          reloaded.count == 1 && reloaded[0].id == personal.id
            && reloaded[0].secret == personal.secret
            && reloaded[0].createdAt == personal.createdAt,
          "got \(reloaded.map { "\($0.name)/\($0.id)" })")
}

// MARK: - App model: corrupt file
// The seam: a corrupt file in, the popover's error line and refused mutations out; the file's bytes
// and mode out.

do {
    func writeFile(_ text: String, _ name: String) -> URL {
        let directory = tempRoot.appendingPathComponent(name).appendingPathComponent("nested")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let file = directory.appendingPathComponent("secrets.json")
        try? text.write(to: file, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return file
    }

    let unparsable = writeFile(#"{"version": 1, "entries": ["#, "model-corrupt-json")
    let model = AppModel(store: Store(path: unparsable))
    check("a model loaded from an unparsable file reports the problem in a line",
          model.fileError?.contains("secrets.json") == true,
          "got \(String(describing: model.fileError))")

    let missing = AppModel(store: Store(path: tempRoot.appendingPathComponent("model-missing/secrets.json")))
    check("a missing file is not a corrupt state", missing.fileError == nil,
          "got \(String(describing: missing.fileError))")

    let before = try? Data(contentsOf: unparsable)
    let beforeMode = (try? FileManager.default.attributesOfItem(atPath: unparsable.path)[.posixPermissions]) as? Int
    let draft = EntryDraft(name: "Work", secret: "JBSWY3DPEHPK3PXP")
    check("a corrupt model refuses an add, naming the problem",
          model.add(draft)?.contains("secrets.json") == true,
          "got \(String(describing: model.add(draft)))")
    check("a corrupt model refuses a rename, naming the problem",
          model.rename("a", to: "B")?.contains("secrets.json") == true,
          "got \(String(describing: model.rename("a", to: "B")))")
    check("a corrupt model refuses a delete, naming the problem",
          model.delete("a")?.contains("secrets.json") == true,
          "got \(String(describing: model.delete("a")))")
    check("a corrupt model lists no entries after the refused saves",
          model.entries.isEmpty, "got \(model.entries.map(\.name))")
    check("no save in the corrupt state changes the file's bytes",
          (try? Data(contentsOf: unparsable)) == before)
    check("no save in the corrupt state changes the file's mode",
          (try? FileManager.default.attributesOfItem(atPath: unparsable.path)[.posixPermissions]) as? Int == 0o600,
          "got \(beforeMode.map { String($0, radix: 8) } ?? "nil")")

    let domainFile = writeFile(
        #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "A", "secret": "JBSWY3DPEHPK3PXP", "digits": 7}]}"#,
        "model-corrupt-domain")
    let domain = AppModel(store: Store(path: domainFile))
    check("a corrupt line names the problem and never a secret",
          domain.fileError?.isEmpty == false
            && domain.fileError?.contains("JBSWY3DPEHPK3PXP") == false,
          "got \(String(describing: domain.fileError))")

    let repairedFile = writeFile(
        #"{"version": 1, "entries": [{"id": "7c9e6679-7425-40de-944b-e07fc1f90ae7", "name": "Mail", "secret": "JBSWY3DPEHPK3PXP"}]}"#,
        "model-repaired")
    let repaired = AppModel(store: Store(path: repairedFile))
    check("after the file is repaired by hand, the next launch lists its entries again",
          repaired.fileError == nil && repaired.entries.map(\.name) == ["Mail"],
          "got \(String(describing: repaired.fileError)) and \(repaired.entries.map(\.name))")
}

print(failures == 0 ? "\(checks) checks passed" : "\(failures) of \(checks) checks failed")
exit(failures == 0 ? 0 : 1)