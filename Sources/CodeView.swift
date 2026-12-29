import AppKit
import SwiftUI

/// Read-only source viewer: line numbers, find, wrapping and copy.
struct CodeView: View {
    let document: CodeDocument
    /// Finder keeps key presses for itself while Quick Look is open, so nothing there may need typing.
    var canType = CodeView.hostDeliversKeys
    #if FOLDER_EXTENSION
    static let hostDeliversKeys = false
    #else
    static let hostDeliversKeys = true
    #endif
    @AppStorage("codeWrapLines") private var wraps = false
    @State private var query = ""
    @State private var matches: [NSRange] = []
    @State private var current = 0
    @State private var copied = false
    @FocusState private var finding: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    if canType {
                        TextField("Find", text: $query).textFieldStyle(.plain).frame(width: 130).focused($finding)
                            .onSubmit { step(1) }.onExitCommand { query = "" }
                    } else if query.isEmpty {
                        Text("Select text to find it").foregroundStyle(.secondary).fixedSize()
                        PasteButton(payloadType: String.self) { values in
                            Task { @MainActor in if let term = CodeDocument.searchTerm(values.first ?? "") { find(term) } }
                        }.labelStyle(.iconOnly).controlSize(.small).help("Find the text on the clipboard")
                    } else {
                        Text(query).lineLimit(1).truncationMode(.middle).frame(maxWidth: 150).fixedSize(horizontal: true, vertical: false)
                    }
                    if !query.isEmpty {
                        Text(position).font(.caption).monospacedDigit().foregroundStyle(.secondary).fixedSize()
                        Button { step(-1) } label: { Image(systemName: "chevron.up") }.help(canType ? "Previous match (⇧⌘G)" : "Previous match").accessibilityLabel("Previous match").keyboardShortcut("g", modifiers: [.command, .shift]).disabled(matches.isEmpty)
                        Button { step(1) } label: { Image(systemName: "chevron.down") }.help(canType ? "Next match (⌘G)" : "Next match").accessibilityLabel("Next match").keyboardShortcut("g", modifiers: .command).disabled(matches.isEmpty)
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.accessibilityLabel("Clear search")
                    }
                }.buttonStyle(.plain).padding(.horizontal, 8).padding(.vertical, 5).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
                Toggle(isOn: $wraps) { Image(systemName: "arrow.turn.down.left") }.toggleStyle(.button).help("Wrap long lines").accessibilityLabel("Wrap long lines")
                Button {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(document.text, forType: .string); copied = true
                } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc") }.help(document.truncated ? "Copy the text shown" : "Copy all text").accessibilityLabel("Copy text")
            }.padding(.horizontal, 16).padding(.vertical, 8)
            Divider()
            if document.text.isEmpty { Text("This file is empty").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity) }
            else { CodeTextView(document: document, wraps: wraps, matches: matches, current: current, selected: canType ? nil : { term, range in find(term, at: range) }) }
            if document.truncated { Divider(); Text("Preview limited to the first 128 KB.").font(.caption).foregroundStyle(.secondary).padding(6) }
        }
        .background { if canType { Button("Find in file") { finding = true }.keyboardShortcut("f", modifiers: .command).hidden() } }
        .onChange(of: query) { if canType || query.isEmpty { find(query) } }
    }
    private var summary: String {
        let lines = "\(document.lineCount.formatted()) \(document.lineCount == 1 ? "line" : "lines")"
        return "\(document.language) · \(lines)\(document.truncated ? " shown" : "") · \(document.encoding)"
    }
    private var position: String {
        matches.isEmpty ? "None" : "\(current + 1) of \(matches.count)\(matches.count == CodeDocument.maximumMatches ? "+" : "")"
    }
    /// Starts at the selected occurrence, so choosing a word never moves the text under the pointer.
    private func find(_ term: String, at range: NSRange? = nil) {
        query = term
        matches = document.matches(term)
        current = range.flatMap { range in matches.lastIndex { $0.location <= range.location } } ?? 0
    }
    private func step(_ offset: Int) {
        guard !matches.isEmpty else { return }
        current = (current + offset + matches.count) % matches.count
    }
}

struct CodeTextView: NSViewRepresentable {
    let document: CodeDocument
    let wraps: Bool
    let matches: [NSRange]
    let current: Int
    var selected: ((String, NSRange) -> Void)?
    func makeNSView(context: Context) -> CodeScrollView { CodeScrollView(document: document) }
    func updateNSView(_ view: CodeScrollView, context: Context) {
        view.selected = selected
        view.show(document)
        view.setWraps(wraps)
        view.mark(matches, current: current)
    }
}

final class CodeScrollView: NSScrollView, NSTextViewDelegate {
    var selected: ((String, NSRange) -> Void)?
    let text: NSTextView
    private(set) var document: CodeDocument
    private(set) var wraps: Bool?
    private var marked: [NSRange] = []
    private var currentMark: NSRange?

    init(document: CodeDocument) {
        self.document = document
        // TextKit 1: the ruler needs line-fragment positions and find uses temporary attributes.
        text = NSTextView(usingTextLayoutManager: false)
        super.init(frame: NSRect(x: 0, y: 0, width: 640, height: 400))
        hasVerticalScroller = true; hasHorizontalScroller = true; autohidesScrollers = true; drawsBackground = false
        text.isEditable = false; text.isSelectable = true; text.isRichText = false; text.drawsBackground = false
        text.usesFindPanel = false; text.textContainerInset = NSSize(width: 6, height: 10)
        text.isVerticallyResizable = true; text.minSize = .zero
        text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        text.layoutManager?.allowsNonContiguousLayout = true
        text.setAccessibilityLabel("File contents")
        documentView = text
        text.delegate = self
        text.textStorage?.setAttributedString(document.attributed)
        let ruler = LineNumberRuler(owner: self)
        verticalRulerView = ruler; hasVerticalRuler = true; rulersVisible = true
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(ruler, selector: #selector(LineNumberRuler.refresh), name: NSView.boundsDidChangeNotification, object: contentView)
        NotificationCenter.default.addObserver(ruler, selector: #selector(LineNumberRuler.refresh), name: NSView.frameDidChangeNotification, object: text)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func show(_ value: CodeDocument) {
        guard value !== document else { return }
        document = value; marked = []; currentMark = nil
        text.textStorage?.setAttributedString(value.attributed)
        text.scroll(.zero)
        (verticalRulerView as? LineNumberRuler)?.fit()
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        guard let selected else { return }
        let range = text.selectedRange()
        guard range.length > 0, range.length <= CodeDocument.maximumTerm, NSMaxRange(range) <= (document.text as NSString).length,
              let term = CodeDocument.searchTerm((document.text as NSString).substring(with: range)) else { return }
        selected(term, range)
    }

    func setWraps(_ value: Bool) {
        guard value != wraps, let container = text.textContainer else { return }
        wraps = value
        let top = text.layoutManager?.characterIndexForGlyph(at: visibleGlyphs().location) ?? 0
        text.isHorizontallyResizable = !value
        text.autoresizingMask = value ? [.width] : []
        container.widthTracksTextView = value
        if value { text.setFrameSize(NSSize(width: contentSize.width, height: text.frame.height)) }
        else { container.size = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude) }
        if top > 0 { text.scrollRangeToVisible(NSRange(location: top, length: 0)) }
        verticalRulerView?.needsDisplay = true
    }

    func mark(_ matches: [NSRange], current: Int) {
        guard let manager = text.layoutManager else { return }
        let target = matches.indices.contains(current) ? matches[current] : nil
        guard matches != marked || target != currentMark else { return }
        if matches != marked {
            for range in marked { manager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: range) }
            for range in matches { manager.addTemporaryAttribute(.backgroundColor, value: NSColor.systemYellow.withAlphaComponent(0.35), forCharacterRange: range) }
        } else if let currentMark {
            manager.addTemporaryAttribute(.backgroundColor, value: NSColor.systemYellow.withAlphaComponent(0.35), forCharacterRange: currentMark)
        }
        marked = matches; currentMark = target
        if let target {
            manager.addTemporaryAttribute(.backgroundColor, value: NSColor.systemOrange.withAlphaComponent(0.65), forCharacterRange: target)
            text.scrollRangeToVisible(target)
        }
    }

    func visibleGlyphs() -> NSRange {
        guard let manager = text.layoutManager, let container = text.textContainer else { return NSRange() }
        return manager.glyphRange(forBoundingRect: contentView.bounds.offsetBy(dx: -text.textContainerOrigin.x, dy: -text.textContainerOrigin.y), in: container)
    }
}

/// Numbers each source line once; continuation rows of a wrapped line stay blank.
final class LineNumberRuler: NSRulerView {
    private weak var owner: CodeScrollView?
    private let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular), .foregroundColor: NSColor.secondaryLabelColor]

    init(owner: CodeScrollView) {
        self.owner = owner
        super.init(scrollView: owner, orientation: .verticalRuler)
        clientView = owner.text
        clipsToBounds = true
        setAccessibilityElement(false)
        fit()
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    @objc func refresh() { needsDisplay = true }
    func fit() {
        let digits = max(2, String(owner?.document.lineCount ?? 1).count)
        ruleThickness = ceil((String(repeating: "8", count: digits) as NSString).size(withAttributes: attributes).width) + 18
        needsDisplay = true
    }

    /// Visible line numbers with their vertical position in the text view.
    func visibleLines() -> [(number: Int, y: CGFloat, height: CGFloat)] {
        guard let owner, let manager = owner.text.layoutManager, !owner.document.lineStarts.isEmpty else { return [] }
        let characters = manager.characterRange(forGlyphRange: owner.visibleGlyphs(), actualGlyphRange: nil)
        let starts = owner.document.lineStarts
        var lines: [(number: Int, y: CGFloat, height: CGFloat)] = []
        var index = owner.document.line(at: characters.location)
        while index < starts.count, starts[index] <= NSMaxRange(characters) {
            let rect = manager.lineFragmentRect(forGlyphAt: manager.glyphIndexForCharacter(at: starts[index]), effectiveRange: nil)
            lines.append((index + 1, rect.minY + owner.text.textContainerOrigin.y, rect.height))
            index += 1
        }
        return lines
    }
    override func draw(_ dirtyRect: NSRect) { drawHashMarksAndLabels(in: dirtyRect) }
    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let owner else { return }
        NSColor.separatorColor.setFill()
        NSRect(x: bounds.maxX - 1, y: bounds.minY, width: 1, height: bounds.height).fill()
        for line in visibleLines() {
            let y = convert(NSPoint(x: 0, y: line.y), from: owner.text).y
            let label = String(line.number) as NSString, size = label.size(withAttributes: attributes)
            label.draw(at: NSPoint(x: bounds.maxX - 9 - size.width, y: y + (line.height - size.height) / 2), withAttributes: attributes)
        }
    }
}
