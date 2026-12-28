import AppKit
import SwiftUI

private final class BundleToken {}

extension PreviewViewController {
    func showError(_ error: Error) {
        let message = error.localizedDescription.replacingOccurrences(of:"&",with:"&amp;").replacingOccurrences(of:"<",with:"&lt;").replacingOccurrences(of:">",with:"&gt;")
        webView.loadHTMLString("<html><body style='font:16px -apple-system;padding:32px'><h2>Unable to preview Markdown</h2><p>\(message)</p></body></html>",baseURL:nil)
    }
}

struct MarkdownContent: NSViewControllerRepresentable {
    let url: URL
    func makeNSViewController(context: Context) -> PreviewViewController {
        let controller = PreviewViewController()
        controller.preparePreviewOfFile(at: url) { error in
            if let error, (error as NSError).code != NSUserCancelledError { controller.showError(error) }
        }
        return controller
    }
    func updateNSViewController(_ controller: PreviewViewController, context: Context) {}
    static func dismantleNSViewController(_ controller: PreviewViewController, coordinator: ()) { controller.cancelPreparation() }
}

private struct RenderedMarkdownBox: @unchecked Sendable {
    let source: String
    let attributed: NSAttributedString
}

struct NativeMarkdownContent: View {
    let url: URL
    @State private var source: String?
    @State private var rendered: NSAttributedString?
    @State private var error: String?
    @State private var showSource = false
    var body: some View {
        VStack(spacing:0) {
            Picker("Markdown view",selection:$showSource) { Text("Preview").tag(false); Text("Source").tag(true) }.pickerStyle(.segmented).labelsHidden().frame(width:180).padding(12)
            Divider()
            if let source, let rendered {
                NativeMarkdownText(content: showSource ? NSAttributedString(string:source,attributes:[.font:NSFont.monospacedSystemFont(ofSize:13,weight:.regular),.foregroundColor:NSColor.labelColor]) : rendered)
            } else if let error { ContentUnavailableView("Unable to preview Markdown",systemImage:"doc.badge.ellipsis",description:Text(error)) }
            else { Spacer(); ProgressView("Rendering Markdown…"); Spacer() }
        }.task(id: url.path) {
            source = nil; rendered = nil; error = nil
            let targetURL = url
            let worker = Task.detached(priority: .userInitiated) { () -> RenderedMarkdownBox in
                let text = try MarkdownDocument.read(targetURL)
                if text.utf8.count > 128_000 {
                    return RenderedMarkdownBox(
                        source: text,
                        attributed: NSAttributedString(string: "Formatted preview limited to 128 KB. Use Source for this document.", attributes: [.foregroundColor: NSColor.labelColor, .font: NSFont.systemFont(ofSize: 15)])
                    )
                }
                return RenderedMarkdownBox(source: text, attributed: try nativeMarkdown(text))
            }
            do {
                let result = try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() })
                guard !Task.isCancelled else { return }
                rendered = result.attributed; source = result.source
            }
            catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
}

func nativeMarkdown(_ source: String) throws -> NSAttributedString {
    let tokens = try MarkdownDocument.lexTokens(source: source, bundle: Bundle(for: BundleToken.self))
    return renderNativeTokens(tokens)
}

private func renderNativeTokens(_ tokens: [[String: Any]]) -> NSAttributedString {
    let output = NSMutableAttributedString()
    let baseFont = NSFont.systemFont(ofSize: 15)
    let monoFont = NSFont(name: "Menlo", size: 13) ?? NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)

    func paragraphStyle(spacingBefore: CGFloat = 0, spacingAfter: CGFloat = 10, headIndent: CGFloat = 0, firstLineIndent: CGFloat = 0, lineHeightMultiple: CGFloat = 1.35) -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.paragraphSpacingBefore = spacingBefore
        style.paragraphSpacing = spacingAfter
        style.headIndent = headIndent
        style.firstLineHeadIndent = firstLineIndent
        style.lineHeightMultiple = lineHeightMultiple
        return style
    }

    func font(from base: NSFont, bold: Bool, italic: Bool) -> NSFont {
        var traits: NSFontDescriptor.SymbolicTraits = []
        if bold { traits.insert(.bold) }
        if italic { traits.insert(.italic) }
        if traits.isEmpty { return base }
        let descriptor = base.fontDescriptor.withSymbolicTraits(traits)
        return NSFont(descriptor: descriptor, size: base.pointSize) ?? base
    }

    func appendInline(_ tokens: [[String: Any]], to target: NSMutableAttributedString, baseFont: NSFont, bold: Bool = false, italic: Bool = false, strike: Bool = false, color: NSColor = .labelColor) {
        for token in tokens {
            let type = token["type"] as? String ?? ""
            switch type {
            case "text", "escape":
                if let nested = token["tokens"] as? [[String: Any]] {
                    appendInline(nested, to: target, baseFont: baseFont, bold: bold, italic: italic, strike: strike, color: color)
                } else if let text = token["text"] as? String {
                    var attrs: [NSAttributedString.Key: Any] = [.font: font(from: baseFont, bold: bold, italic: italic), .foregroundColor: color]
                    if strike { attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
                    target.append(NSAttributedString(string: text, attributes: attrs))
                }
            case "strong":
                if let nested = token["tokens"] as? [[String: Any]] {
                    appendInline(nested, to: target, baseFont: baseFont, bold: true, italic: italic, strike: strike, color: color)
                }
            case "em":
                if let nested = token["tokens"] as? [[String: Any]] {
                    appendInline(nested, to: target, baseFont: baseFont, bold: bold, italic: true, strike: strike, color: color)
                }
            case "del":
                if let nested = token["tokens"] as? [[String: Any]] {
                    appendInline(nested, to: target, baseFont: baseFont, bold: bold, italic: italic, strike: true, color: color)
                }
            case "codespan":
                let text = token["text"] as? String ?? ""
                let codeSize = max(12, baseFont.pointSize - 2)
                let codeFont = NSFont(name: "Menlo", size: codeSize) ?? NSFont.monospacedSystemFont(ofSize: codeSize, weight: .regular)
                target.append(NSAttributedString(string: text, attributes: [
                    .font: codeFont,
                    .foregroundColor: color,
                    .backgroundColor: NSColor.quaternaryLabelColor.withAlphaComponent(0.3)
                ]))
            case "link":
                let href = token["href"] as? String ?? ""
                let allowed = href.range(of: #"^(https?:|mailto:)"#, options: [.regularExpression, .caseInsensitive]) != nil
                let nested = token["tokens"] as? [[String: Any]] ?? []
                if allowed, let url = URL(string: href) {
                    let linkText = NSMutableAttributedString()
                    appendInline(nested, to: linkText, baseFont: baseFont, bold: bold, italic: italic, strike: strike, color: .linkColor)
                    linkText.addAttribute(.link, value: url, range: NSRange(location: 0, length: linkText.length))
                    linkText.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: NSRange(location: 0, length: linkText.length))
                    target.append(linkText)
                } else {
                    appendInline(nested, to: target, baseFont: baseFont, bold: bold, italic: italic, strike: strike, color: color)
                }
            case "image":
                let alt = (token["text"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Image"
                target.append(NSAttributedString(string: "▧ \(alt) · image not loaded", attributes: [
                    .font: font(from: baseFont, bold: false, italic: true),
                    .foregroundColor: NSColor.secondaryLabelColor
                ]))
            case "br":
                target.append(NSAttributedString(string: "\n"))
            case "html":
                if let text = token["text"] as? String {
                    target.append(NSAttributedString(string: text, attributes: [.font: baseFont, .foregroundColor: NSColor.secondaryLabelColor]))
                }
            default:
                if let text = token["text"] as? String {
                    target.append(NSAttributedString(string: text, attributes: [.font: font(from: baseFont, bold: bold, italic: italic), .foregroundColor: color]))
                }
            }
        }
    }

    func highlightCode(_ source: String, language: String, indent: CGFloat) -> NSAttributedString {
        let lang = language.split(whereSeparator: { $0.isWhitespace }).first.map { String($0).lowercased() } ?? ""
        let supported: Set<String> = ["swift","javascript","js","typescript","ts","json","python","py","bash","sh","shell","c","cpp","css"]
        let blockStyle = paragraphStyle(spacingBefore: 4, spacingAfter: 12, headIndent: indent + 10, firstLineIndent: indent + 10, lineHeightMultiple: 1.25)
        let bg = NSColor.quaternaryLabelColor.withAlphaComponent(0.22)
        if source.count > 65536 || !supported.contains(lang) {
            return NSAttributedString(string: source + "\n", attributes: [.font: monoFont, .foregroundColor: NSColor.labelColor, .backgroundColor: bg, .paragraphStyle: blockStyle])
        }
        let keywords: Set<String> = ["let","var","func","return","import","class","struct","enum","protocol","extension","if","else","guard","switch","case","default","for","while","in","try","catch","throw","throws","async","await","actor","public","private","static","final","true","false","nil","null","const","function","new","typeof","export","from","def","lambda","with","as","pass","None","True","False","int","void","auto","include"]
        let kwColor = NSColor(srgbRed: 0.60, green: 0.33, blue: 0.73, alpha: 1)
        let strColor = NSColor(srgbRed: 0.20, green: 0.53, blue: 0.29, alpha: 1)
        let cmtColor = NSColor.secondaryLabelColor
        let numColor = NSColor(srgbRed: 0.70, green: 0.47, blue: 0.13, alpha: 1)
        let result = NSMutableAttributedString()
        let chars = Array(source)
        var i = 0
        while i < chars.count {
            let begin = i
            let ch = chars[i]
            var color: NSColor = .labelColor
            if ch == "\"" || ch == "'" {
                color = strColor; i += 1
                while i < chars.count {
                    if chars[i] == "\\" { i = min(i + 2, chars.count); continue }
                    let cur = chars[i]; i += 1
                    if cur == ch { break }
                }
            } else if (i + 1 < chars.count && ch == "/" && chars[i + 1] == "/") || (ch == "#" && ["python","py","bash","sh","shell"].contains(lang)) {
                color = cmtColor
                while i < chars.count && chars[i] != "\n" { i += 1 }
            } else if i + 1 < chars.count && ch == "/" && chars[i + 1] == "*" {
                color = cmtColor; i += 2
                while i + 1 < chars.count && !(chars[i] == "*" && chars[i + 1] == "/") { i += 1 }
                i = min(chars.count, i + 2)
            } else if ch.isASCII && (ch.isLetter || ch == "_" || ch == "$") {
                i += 1
                while i < chars.count && chars[i].isASCII && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_" || chars[i] == "$") { i += 1 }
                if keywords.contains(String(chars[begin..<i])) { color = kwColor }
            } else if ch.isASCII && ch.isNumber {
                color = numColor; i += 1
                while i < chars.count && (chars[i].isNumber || chars[i] == "." || chars[i] == "_" || chars[i] == "x" || chars[i] == "X" || ("a"..."f").contains(chars[i]) || ("A"..."F").contains(chars[i])) { i += 1 }
            } else {
                i += 1
            }
            result.append(NSAttributedString(string: String(chars[begin..<i]), attributes: [.font: monoFont, .foregroundColor: color, .backgroundColor: bg, .paragraphStyle: blockStyle]))
        }
        result.append(NSAttributedString(string: "\n", attributes: [.font: monoFont, .paragraphStyle: blockStyle]))
        return result
    }

    func headingFont(_ token: [String: Any]) -> NSFont {
        let sizes: [CGFloat] = [24, 20, 17, 15, 14, 13]
        return NSFont.systemFont(ofSize: sizes[max(1, min(6, token["depth"] as? Int ?? 1)) - 1], weight: .bold)
    }

    func appendBlocks(_ blocks: [[String: Any]], indent: CGFloat = 0, quoteColor: NSColor = .labelColor) {
        for token in blocks {
            let type = token["type"] as? String ?? ""
            switch type {
            case "space":
                continue
            case "heading":
                let headingFont = headingFont(token)
                let p = paragraphStyle(spacingBefore: output.length == 0 ? 0 : 14, spacingAfter: 6, headIndent: indent, firstLineIndent: indent)
                let line = NSMutableAttributedString()
                if let inline = token["tokens"] as? [[String: Any]] {
                    appendInline(inline, to: line, baseFont: headingFont, bold: true, color: quoteColor)
                } else if let text = token["text"] as? String {
                    line.append(NSAttributedString(string: text, attributes: [.font: headingFont, .foregroundColor: quoteColor]))
                }
                line.append(NSAttributedString(string: "\n"))
                line.addAttribute(.paragraphStyle, value: p, range: NSRange(location: 0, length: line.length))
                output.append(line)
            case "paragraph", "text":
                let p = paragraphStyle(spacingAfter: 10, headIndent: indent, firstLineIndent: indent)
                let line = NSMutableAttributedString()
                if let inline = token["tokens"] as? [[String: Any]] {
                    appendInline(inline, to: line, baseFont: baseFont, color: quoteColor)
                } else if let text = token["text"] as? String {
                    line.append(NSAttributedString(string: text, attributes: [.font: baseFont, .foregroundColor: quoteColor]))
                }
                line.append(NSAttributedString(string: "\n"))
                line.addAttribute(.paragraphStyle, value: p, range: NSRange(location: 0, length: line.length))
                output.append(line)
            case "code":
                let text = token["text"] as? String ?? ""
                let lang = token["lang"] as? String ?? ""
                output.append(highlightCode(text, language: lang, indent: indent))
            case "blockquote":
                if let nested = token["tokens"] as? [[String: Any]] {
                    appendBlocks(nested, indent: indent + 18, quoteColor: .secondaryLabelColor)
                }
            case "list":
                let ordered = token["ordered"] as? Bool ?? false
                var number = token["start"] as? Int ?? 1
                let items = token["items"] as? [[String: Any]] ?? []
                for item in items {
                    let isTask = item["task"] as? Bool ?? false
                    let checked = item["checked"] as? Bool ?? false
                    let marker = isTask ? (checked ? "☑ " : "☐ ") : (ordered ? "\(number). " : "• ")
                    number += 1
                    let itemIndent = indent + 18
                    let p = paragraphStyle(spacingAfter: 4, headIndent: itemIndent, firstLineIndent: indent)
                    let line = NSMutableAttributedString(string: marker, attributes: [.font: baseFont, .foregroundColor: quoteColor])
                    // Leading text shares the marker's line. Every later block (code, table, quote,
                    // paragraph, nested list) keeps its own layout, indented under the item.
                    var blocks = (item["tokens"] as? [[String: Any]] ?? []).filter { !["space", "checkbox"].contains($0["type"] as? String ?? "") }
                    if let first = blocks.first, let type = first["type"] as? String, ["text", "paragraph", "heading"].contains(type) {
                        blocks.removeFirst()
                        let leadFont = type == "heading" ? headingFont(first) : baseFont
                        if let inline = first["tokens"] as? [[String: Any]] {
                            appendInline(inline, to: line, baseFont: leadFont, bold: type == "heading", color: quoteColor)
                        } else if let text = first["text"] as? String {
                            line.append(NSAttributedString(string: text, attributes: [.font: leadFont, .foregroundColor: quoteColor]))
                        }
                    }
                    line.append(NSAttributedString(string: "\n"))
                    line.addAttribute(.paragraphStyle, value: p, range: NSRange(location: 0, length: line.length))
                    output.append(line)
                    appendBlocks(blocks, indent: itemIndent, quoteColor: quoteColor)
                }
            case "table":
                let header = token["header"] as? [[String: Any]] ?? []
                let rows = token["rows"] as? [[[String: Any]]] ?? []
                let colCount = max(1, header.count)
                let table = NSTextTable()
                table.numberOfColumns = colCount
                table.collapsesBorders = true
                table.hidesEmptyCells = false
                table.layoutAlgorithm = .fixedLayoutAlgorithm
                table.setContentWidth(100, type: .percentageValueType)
                let allRows = (header.isEmpty ? [] : [header]) + rows
                for (rowIndex, rowCells) in allRows.enumerated() {
                    let isHeader = !header.isEmpty && rowIndex == 0
                    for colIndex in 0..<colCount {
                        let block = NSTextTableBlock(table: table, startingRow: rowIndex, rowSpan: 1, startingColumn: colIndex, columnSpan: 1)
                        block.setContentWidth(100 / CGFloat(colCount), type: .percentageValueType)
                        block.setWidth(0, type: .absoluteValueType, for: .margin)
                        block.setWidth(0.5, type: .absoluteValueType, for: .border)
                        block.setWidth(6, type: .absoluteValueType, for: .padding)
                        block.setBorderColor(.separatorColor)
                        block.setValue(96, type: .absoluteValueType, for: .minimumWidth)
                        if isHeader { block.backgroundColor = NSColor.quaternaryLabelColor.withAlphaComponent(0.18) }
                        let cellStyle = NSMutableParagraphStyle()
                        cellStyle.textBlocks = [block]
                        cellStyle.paragraphSpacing = 0
                        cellStyle.paragraphSpacingBefore = 0
                        let cellStr = NSMutableAttributedString()
                        if colIndex < rowCells.count {
                            let cellToken = rowCells[colIndex]
                            if let inline = cellToken["tokens"] as? [[String: Any]] {
                                appendInline(inline, to: cellStr, baseFont: baseFont, bold: isHeader, color: quoteColor)
                            } else if let text = cellToken["text"] as? String {
                                cellStr.append(NSAttributedString(string: text, attributes: [.font: font(from: baseFont, bold: isHeader, italic: false), .foregroundColor: quoteColor]))
                            }
                        }
                        cellStr.append(NSAttributedString(string: "\n"))
                        cellStr.addAttribute(.paragraphStyle, value: cellStyle, range: NSRange(location: 0, length: cellStr.length))
                        output.append(cellStr)
                    }
                }
                output.append(NSAttributedString(string: "\n", attributes: [.paragraphStyle: paragraphStyle(spacingAfter: 6)]))
            case "hr":
                let p = paragraphStyle(spacingBefore: 6, spacingAfter: 10, headIndent: indent, firstLineIndent: indent)
                output.append(NSAttributedString(string: "────────────────────────────────\n", attributes: [.font: baseFont, .foregroundColor: NSColor.separatorColor, .paragraphStyle: p]))
            case "html":
                if let text = token["text"] as? String {
                    let p = paragraphStyle(spacingAfter: 8, headIndent: indent, firstLineIndent: indent)
                    output.append(NSAttributedString(string: text + "\n", attributes: [.font: monoFont, .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: p]))
                }
            default:
                if let text = token["text"] as? String, !text.isEmpty {
                    let p = paragraphStyle(spacingAfter: 8, headIndent: indent, firstLineIndent: indent)
                    output.append(NSAttributedString(string: text + "\n", attributes: [.font: baseFont, .foregroundColor: quoteColor, .paragraphStyle: p]))
                }
            }
        }
    }

    appendBlocks(tokens)
    return output
}

func nativeMarkdownBody(_ original: String) throws -> NSAttributedString {
    var body = original
    // Native attributed text cannot resolve HTML fragment targets; avoid presenting a dead TOC.
    if body.hasPrefix("<details class=\"toc\">"), let end = body.range(of: "</details>") { body.removeSubrange(body.startIndex..<end.upperBound) }
    // AppKit imports row-group tags as separate blocks, introducing gaps
    // between table headers and body. Keep rows in a single native table.
    body = body.replacingOccurrences(of:"</?(thead|tbody|tfoot)(?:\\s[^>]*)?>",with:"",options:.regularExpression)
    let htmlDocument = "<html><head><meta charset='utf-8'><style>body{font:15px -apple-system;color:#000000;line-height:1.5}pre,code{font-family:Menlo;font-size:13px}table{border-collapse:collapse}td,th{border:1px solid #b0b0b0;padding:8px}a{color:#2876d7}.tok-keyword{color:#9955bb}.tok-string{color:#328649}.tok-comment{color:#888888}.tok-number{color:#b27822}</style></head><body>\(body)</body></html>"
    let result = NSMutableAttributedString(attributedString:try NSAttributedString(data:Data(htmlDocument.utf8),options:[.documentType:NSAttributedString.DocumentType.html,.characterEncoding:String.Encoding.utf8.rawValue],documentAttributes:nil))
    // HTML import freezes CSS colors using the process's current appearance,
    // which can differ from the hosted view's appearance. Restore semantic body
    // color after import; keep explicit link/syntax colors intact.
    result.enumerateAttribute(.foregroundColor,in:NSRange(location:0,length:result.length)) { value,range,_ in
        let rgb = (value as? NSColor)?.usingColorSpace(.deviceRGB)
        if rgb == nil || (rgb!.redComponent < 0.01 && rgb!.greenComponent < 0.01 && rgb!.blueComponent < 0.01) {
            result.addAttribute(.foregroundColor,value:NSColor.labelColor,range:range)
        }
    }
    // The HTML importer leaves per-cell paragraph margins and incomplete borders.
    // Normalize the native table model rather than relying on unsupported CSS.
    result.enumerateAttribute(.paragraphStyle,in:NSRange(location:0,length:result.length)) { value,range,_ in
        guard let style = value as? NSParagraphStyle,
              style.textBlocks.contains(where: { $0 is NSTextTableBlock }),
              let copy = style.mutableCopy() as? NSMutableParagraphStyle else { return }
        copy.paragraphSpacing = 0; copy.paragraphSpacingBefore = 0
        for case let cell as NSTextTableBlock in copy.textBlocks {
            cell.table.collapsesBorders = true; cell.table.hidesEmptyCells = false
            cell.table.layoutAlgorithm = .fixedLayoutAlgorithm
            cell.table.setContentWidth(100,type:.percentageValueType)
            cell.setContentWidth(100 * CGFloat(cell.columnSpan) / CGFloat(max(1,cell.table.numberOfColumns)),type:.percentageValueType)
            cell.setWidth(0,type:.absoluteValueType,for:.margin)
            cell.setWidth(0.5,type:.absoluteValueType,for:.border)
            cell.setWidth(6,type:.absoluteValueType,for:.padding)
            cell.setBorderColor(.separatorColor)
            cell.setValue(96,type:.absoluteValueType,for:.minimumWidth)
        }
        result.addAttribute(.paragraphStyle,value:copy,range:range)
    }
    return result
}
struct NativeMarkdownText: NSViewRepresentable {
    let content: NSAttributedString
    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator: NSObject, NSTextViewDelegate {
        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            guard let url = (link as? URL) ?? (link as? String).flatMap(URL.init(string:)) else { return true }
            if ["https", "http", "mailto"].contains(url.scheme?.lowercased() ?? "") { NSWorkspace.shared.open(url) }
            return true
        }
    }
    func makeNSView(context:Context) -> NSScrollView {
        let scroll = MarkdownScrollView(); scroll.hasVerticalScroller = true; scroll.hasHorizontalScroller = true; scroll.autohidesScrollers = true; scroll.drawsBackground = false
        let text = NSTextView(frame:NSRect(x:0,y:0,width:640,height:480)); text.isEditable = false; text.isSelectable = true; text.delegate = context.coordinator; text.drawsBackground = false
        text.textContainerInset = NSSize(width:24,height:20); text.isVerticallyResizable = true; text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]; text.textContainer?.widthTracksTextView = true
        text.minSize = .zero; text.maxSize = NSSize(width:CGFloat.greatestFiniteMagnitude,height:CGFloat.greatestFiniteMagnitude)
        scroll.documentView = text; text.textStorage?.setAttributedString(content); scroll.needsLayout = true
        return scroll
    }
    func updateNSView(_ scroll:NSScrollView,context:Context) { if let text = scroll.documentView as? NSTextView, text.attributedString() != content { text.textStorage?.setAttributedString(content); scroll.needsLayout = true } }
}

/// NSTextView's default zero-sized document frame does not follow a SwiftUI
/// viewport. Table layout may expose borders while all glyphs are clipped.
final class MarkdownScrollView: NSScrollView {
    private var sizing = false
    override func layout() {
        super.layout()
        guard !sizing, let text = documentView as? NSTextView,
              let container = text.textContainer, let manager = text.layoutManager else { return }
        sizing = true; defer { sizing = false }
        var columns = 0
        text.textStorage?.enumerateAttribute(.paragraphStyle,in:NSRange(location:0,length:text.string.utf16.count)) { value,_,_ in
            if let style = value as? NSParagraphStyle { for case let block as NSTextTableBlock in style.textBlocks { columns = max(columns,block.table.numberOfColumns) } }
        }
        let width = max(1,contentView.bounds.width,CGFloat(min(columns,20)*108))
        let textWidth = max(1,width - text.textContainerInset.width*2)
        if container.containerSize.width != textWidth { container.containerSize = NSSize(width:textWidth,height:CGFloat.greatestFiniteMagnitude) }
        manager.ensureLayout(for:container)
        let height = max(contentView.bounds.height,ceil(manager.usedRect(for:container).height)+text.textContainerInset.height*2)
        let size = NSSize(width:width,height:height)
        if text.frame.size != size { text.setFrameSize(size) }
    }
}
