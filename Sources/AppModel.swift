import Combine
import Foundation

/// Owns the entry list: every mutation rewrites the file first, then publishes the new list.
final class AppModel: ObservableObject {
    @Published private(set) var entries: [Entry]
    /// The popover's corrupt state: non-nil when the file on disk did not parse at launch.
    @Published private(set) var fileError: String?
    /// True while the popover is on screen, so the row clock ticks only when it can be seen.
    @Published private(set) var isPopoverOpen = false
    /// True while a sheet or alert of the popover's own is on screen. The pointer is then over
    /// another window, and that must not read as having left the popover.
    @Published private(set) var isDialogPresented = false
    private var store: Store

    init(store: Store = Store()) {
        var loading = store
        let result = loading.load()
        self.store = loading
        switch result {
        case .success(let loaded):
            entries = loaded
            fileError = nil
        case .failure(let error):
            entries = []
            fileError = error.line
        }
    }

    func setPopoverOpen(_ open: Bool) {
        isPopoverOpen = open
    }

    func setDialogPresented(_ shown: Bool) {
        isDialogPresented = shown
    }

    /// The stored entry holding an equal secret, compared after Base32 normalisation.
    func duplicate(of secret: String) -> Entry? {
        guard let normalized = Base32.normalize(secret) else { return nil }
        return entries.first { Base32.normalize($0.secret) == normalized }
    }

    /// The sheet's line for a refused duplicate; it names the entry, never the secret.
    static func duplicateLine(_ entry: Entry) -> String {
        "Secret already stored as \(entry.name)"
    }

    /// Adds the draft and returns nil, or returns the sheet's error line with nothing changed.
    func add(_ draft: EntryDraft) -> String? {
        if let existing = duplicate(of: draft.secret) {
            return Self.duplicateLine(existing)
        }
        let next = (entries + [draft.entry()]).sorted(by: Entry.newestFirst)
        return commit(next)
    }

    /// Changes only the name, at the entry's existing position; nil, or the sheet's error line.
    func rename(_ id: String, to name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ImportError.missingName.message }
        let next = entries.map { entry -> Entry in
            guard entry.id == id else { return entry }
            var renamed = entry
            renamed.name = trimmed
            return renamed
        }
        return commit(next)
    }

    /// Removes the entry with that id; nil, or the line naming the write failure.
    func delete(_ id: String) -> String? {
        commit(entries.filter { $0.id != id })
    }

    private func commit(_ next: [Entry]) -> String? {
        switch store.save(next) {
        case .success:
            entries = next
            return nil
        case .failure(let error):
            return error.line
        }
    }
}