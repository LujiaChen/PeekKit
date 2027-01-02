import SwiftUI

enum PreviewHost {
    /// Finder keeps key presses for itself while Quick Look is open, so nothing there may need typing.
    #if FOLDER_EXTENSION
    static let deliversKeys = false
    #else
    static let deliversKeys = true
    #endif
}

/// Narrows a listing by name or path and by file type. Folders never match a type.
struct NameFilter: Equatable, Sendable {
    var query = ""
    var type: String?
    var isActive: Bool { !query.isEmpty || type != nil }
    func includes(_ name: String, isFolder: Bool) -> Bool {
        (query.isEmpty || name.localizedStandardContains(query)) && (type == nil || !isFolder && FileType.key(name) == type)
    }
}

struct FileType: Identifiable, Equatable, Sendable {
    /// Lowercase extension; empty for files without one.
    let id: String
    let count: Int
    var title: String { "\(Self.label(id)) (\(count.formatted()))" }
    static let maximum = 40
    static func key(_ name: String) -> String { (name as NSString).pathExtension.lowercased() }
    static func label(_ id: String) -> String { id.isEmpty ? "No extension" : "." + id }
    /// The most common types first.
    static func counts(_ names: some Sequence<String>) -> [FileType] {
        let types = Dictionary(names.map { (key($0), 1) }, uniquingKeysWith: +).map { FileType(id: $0.key, count: $0.value) }
        return Array(types.sorted { $0.count == $1.count ? $0.id < $1.id : $0.count > $1.count }.prefix(maximum))
    }
}

/// The system paste button: reads the clipboard only when clicked, without a permission prompt.
struct PasteTermButton: View {
    /// Fixed so the content below does not move when the button gives way to the search text.
    static let rowHeight: CGFloat = 22
    let help: String
    let action: @MainActor (String) -> Void
    var body: some View {
        PasteButton(payloadType: String.self) { values in
            Task { @MainActor in if let term = CodeDocument.searchTerm(values.first ?? "") { action(term) } }
        }.labelStyle(.titleOnly).buttonStyle(.bordered).controlSize(.small).fixedSize().help(help)
    }
}

/// Mouse-only replacement for a filter text field.
struct TypeFilterBar: View {
    @Binding var query: String
    @Binding var type: String?
    let types: [FileType]
    let noun: String
    var body: some View {
        HStack(spacing: 8) {
            Text("Show").foregroundStyle(.secondary)
            Menu(type.map(FileType.label) ?? "All types") {
                Picker("File type", selection: $type) {
                    Text("All types").tag(String?.none)
                    ForEach(types) { Text($0.title).tag(String?.some($0.id)) }
                }.pickerStyle(.inline).labelsHidden()
            }.fixedSize().disabled(types.isEmpty && type == nil).accessibilityLabel("File type").help("Show one type of file")
            if query.isEmpty {
                Text("or find a copied \(noun)").foregroundStyle(.secondary).lineLimit(1)
                PasteTermButton(help: "Find the \(noun) on the clipboard") { query = $0.trimmingCharacters(in: .whitespaces) }
            } else {
                Text("matching").foregroundStyle(.secondary)
                Text(query).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 0)
            if !query.isEmpty || type != nil {
                Button { query = ""; type = nil } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).help("Clear filter").accessibilityLabel("Clear filter")
            }
        }.frame(height: PasteTermButton.rowHeight)
    }
}
