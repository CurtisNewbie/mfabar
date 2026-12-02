import AppKit
import SwiftUI

struct PopoverView: View {
    /// Add and rename share one sheet; one item-based presentation avoids stacking two .sheet modifiers.
    private enum Sheet: Identifiable {
        case add
        case rename(Entry)

        var id: String {
            switch self {
            case .add: return "add"
            case .rename(let entry): return entry.id
            }
        }
    }

    @ObservedObject var model: AppModel
    @State private var sheet: Sheet?
    @State private var pendingDelete: Entry?
    @State private var deleteError: String?
    @State private var now = Date()

    @AppStorage("mfabar.maskCodes") private var maskCodes = true

    private static let rowHeight: CGFloat = 52
    /// Wide enough for a name beside a grouped eight-digit code and the 320 pt sheet.
    private static let width: CGFloat = 320
    private static let visibleRowLimit = 8

    var body: some View {
        Group {
            if let fileError = model.fileError {
                VStack(spacing: 10) {
                    Text(fileError)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Reveal in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([Store.defaultPath])
                    }
                }
                .padding(20)
                .frame(width: Self.width)
            } else if model.entries.isEmpty {
                VStack(spacing: 0) {
                    header

                    Text("No entries yet")
                        .foregroundStyle(.secondary)
                        .padding(20)
                }
                .frame(width: Self.width)
            } else {
                VStack(spacing: 0) {
                    header

                    // One subtree across open and closed: the clock drives `now`, it never swaps the list out.
                    list(at: now)
                }
                .frame(width: Self.width)
            }
        }
        .sheet(item: $sheet) { selection in
            switch selection {
            case .add: AddEntryView(model: model)
            case .rename(let entry): AddEntryView(model: model, editing: entry)
            }
        }
        .confirmationDialog(pendingDelete.map { "Delete \($0.name)?" } ?? "",
                            isPresented: Binding(get: { pendingDelete != nil },
                                                 set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let entry = pendingDelete, let line = model.delete(entry.id) {
                    deleteError = line
                }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        }
        .alert("Could not delete", isPresented: Binding(get: { deleteError != nil },
                                                        set: { if !$0 { deleteError = nil } })) {
            Button("OK") { deleteError = nil }
        } message: {
            Text(deleteError ?? "")
        }
        // Ticks only while the popover is open; closing cancels the task and the list holds still.
        .task(id: model.isPopoverOpen) {
            guard model.isPopoverOpen else { return }
            while !Task.isCancelled {
                now = .now
                try? await Task.sleep(for: .seconds(1))
            }
        }
        // Runs in the same update as the open, so the first visible frame shows live codes rather
        // than whatever `now` was when the app launched.
        .onChange(of: model.isPopoverOpen) { open in
            if open { now = .now }
        }
        // A sheet or alert is another window: the app delegate must not read the pointer on it as
        // having left the popover.
        .onChange(of: dialogPresented) { model.setDialogPresented($0) }
    }

    /// True while the popover hosts a sheet or an alert of its own.
    private var dialogPresented: Bool {
        sheet != nil || pendingDelete != nil || deleteError != nil
    }

    private func list(at now: Date) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(model.entries) { entry in
                    EntryRow(entry: entry, now: now, masked: maskCodes)
                        .contextMenu {
                            Button("Rename") { sheet = .rename(entry) }
                            Button("Delete", role: .destructive) {
                                pendingDelete = entry
                            }
                        }
                }
            }
        }
        .frame(height: Self.rowHeight * CGFloat(min(model.entries.count, Self.visibleRowLimit)))
    }

    /// The bar above the rows: the only configuration lives behind the gear, and every state that
    /// can list entries can add one.
    private var header: some View {
        HStack(spacing: 6) {
            Spacer()
            configMenu
            addButton
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
    }

    /// A menu, not a switch, so the list keeps its height and the option stays out of the rows' way.
    private var configMenu: some View {
        Menu {
            Toggle("Mask codes", isOn: $maskCodes)
        } label: {
            Image(systemName: "gearshape")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Settings")
    }

    private var addButton: some View {
        Button {
            sheet = .add
        } label: {
            Label("Add entry", systemImage: "plus")
        }
        .buttonStyle(.borderless)
    }
}