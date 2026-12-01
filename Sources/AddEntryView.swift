import AppKit
import SwiftUI

struct AddEntryView: View {
    @ObservedObject var model: AppModel
    /// The stored entry being renamed; nil when the sheet is adding a new one.
    var editing: Entry?

    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var secret: String
    @State private var digits: Int
    @State private var period: String
    @State private var algorithm: Algorithm
    @State private var error: String?
    /// True while the Paste button's image decode is in flight.
    @State private var parsing = false
    @State private var decoding: Task<Void, Never>?
    @FocusState private var nameFocused: Bool

    init(model: AppModel, editing: Entry? = nil) {
        self.model = model
        self.editing = editing
        _name = State(initialValue: editing?.name ?? "")
        _secret = State(initialValue: "")
        _digits = State(initialValue: editing?.digits ?? 6)
        _period = State(initialValue: String(editing?.period ?? 30))
        _algorithm = State(initialValue: editing?.algorithm ?? .sha1)
    }

    /// Non-nil only when the sheet's fields describe an entry that can be saved.
    private var validation: Result<EntryDraft, ImportError> {
        EntryDraft.manual(name: name, secret: secret, digits: digits,
                          period: Int(period) ?? 0, algorithm: algorithm)
    }

    private var draft: EntryDraft? { try? validation.get() }

    /// The stored entry holding the typed secret, once it decodes; the sheet refuses it before Save.
    private var duplicate: Entry? {
        guard editing == nil, !secret.isEmpty else { return nil }
        return model.duplicate(of: secret)
    }

    /// A rename has no secret to judge, so only the name decides whether Save is enabled.
    private var canSave: Bool {
        if editing != nil {
            return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return !parsing && draft != nil && duplicate == nil
    }

    /// The first failure, shown once there is something to judge; nil while the sheet is blank.
    private var validationLine: String? {
        if let error { return error }
        if let duplicate { return AppModel.duplicateLine(duplicate) }
        guard editing == nil, !secret.isEmpty else { return nil }
        if case .failure(let failure) = validation { return failure.message }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(editing == nil ? "Add Entry" : "Rename Entry")
                .font(.headline)
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($nameFocused)
            SecureField(editing == nil ? "Secret" : "Secret (hidden)", text: $secret)
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .disabled(editing != nil)
            HStack(spacing: 8) {
                Picker("Digits", selection: $digits) {
                    ForEach(Entry.digitOptions, id: \.self) { option in
                        Text("\(option)").tag(option)
                    }
                }
                .frame(width: 90)
                TextField("Period", text: $period)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 60)
                Picker("Algorithm", selection: $algorithm) {
                    ForEach(Algorithm.allCases, id: \.self) { algorithm in
                        Text(algorithm.rawValue).tag(algorithm)
                    }
                }
            }
            .disabled(editing != nil)
            if let validationLine {
                Text(validationLine)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if editing == nil {
                    Button("Paste") { paste() }
                        .disabled(parsing)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
        }
        .padding(16)
        .frame(width: 320)
        .onAppear {
            // The field is not in the window on the sheet's first pass, so focus lands a tick later.
            DispatchQueue.main.async { nameFocused = editing != nil }
        }
        .onDisappear { decoding?.cancel() }
    }

    private func paste() {
        error = nil
        let pasteboard = NSPasteboard.general
        if let image = pasteboard.readObjects(forClasses: [NSImage.self], options: nil)?.first as? NSImage {
            // An image is on the clipboard; one we cannot turn into CGImage is unreadable, not absent.
            guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                error = ImportError.imageNotReadable.message
                return
            }
            parsing = true
            decoding = Task { @MainActor in
                // Vision runs off the main thread; the sheet keeps Save disabled until it answers.
                let decoded = await Task.detached { QRImport.payload(in: cgImage) }.value
                parsing = false
                guard !Task.isCancelled else { return }
                switch decoded {
                case .failure(let failure): error = failure.message
                case .success(let payload): fill(QRImport.parse(payload))
                }
            }
            return
        }
        guard let text = pasteboard.string(forType: .string) else {
            error = ImportError.emptyClipboard.message
            return
        }
        fill(TextImport.parse(text))
    }

    /// Fills the fields from a parsed payload; a bare secret leaves the name and parameters alone.
    private func fill(_ result: Result<EntryDraft, ImportError>) {
        switch result {
        case .failure(let failure):
            error = failure.message
        case .success(let parsed):
            secret = parsed.secret
            // A bare secret carries no name; only an otpauth URI's parameters replace the defaults.
            if !parsed.name.isEmpty {
                name = parsed.name
                digits = parsed.digits
                period = String(parsed.period)
                algorithm = parsed.algorithm
            }
        }
    }

    private func save() {
        if let editing {
            if let line = model.rename(editing.id, to: name) {
                error = line
            } else {
                dismiss()
            }
            return
        }
        switch validation {
        case .failure(let failure):
            error = failure.message
        case .success(let draft):
            if let line = model.add(draft) {
                error = line
            } else {
                dismiss()
            }
        }
    }
}