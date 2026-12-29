import AppKit

enum TextDecoding {
    static let gb18030 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))

    /// Decodes a prefix of a file. Up to three trailing bytes may be dropped because the limit can split a character.
    /// `strict` is for files macOS does not call text: control characters then mean the file is binary.
    static func decode(_ data: Data, truncated: Bool, strict: Bool) -> (text: String, encoding: String)? {
        if data.starts(with: [0xff, 0xfe]) || data.starts(with: [0xfe, 0xff]) {
            return String(data: data.prefix(data.count - data.count % 2), encoding: .utf16).map { ($0, "UTF-16") }
        }
        let body = data.starts(with: [0xef, 0xbb, 0xbf]) ? Data(data.dropFirst(3)) : data
        let trims = 0...(truncated ? min(3, body.count) : 0)
        for trim in trims {
            if let text = String(data: body.dropLast(trim), encoding: .utf8) { return strict && isBinary(body) ? nil : (text, "UTF-8") }
        }
        guard !isBinary(body), looksLikeGB(body) else { return nil }
        for trim in trims { if let text = String(data: body.dropLast(trim), encoding: gb18030) { return (text, "GB18030") } }
        return nil
    }

    private static func isBinary(_ data: Data) -> Bool {
        var controls = 0
        for byte in data {
            if byte == 0 { return true }
            if byte < 32, ![9, 10, 12, 13, 27].contains(byte) { controls += 1 }
        }
        return controls * 50 > data.count
    }

    /// Almost any bytes convert to GB18030, so require the pairs that everyday Chinese text uses.
    /// Other legacy encodings stay unsupported rather than being shown as wrong characters.
    private static func looksLikeGB(_ data: Data) -> Bool {
        let bytes = [UInt8](data); var pairs = 0, common = 0, i = 0
        while i < bytes.count {
            guard bytes[i] >= 0x80 else { i += 1; continue }
            pairs += 1
            if i + 1 < bytes.count, (0xa1...0xf7).contains(bytes[i]), bytes[i + 1] >= 0xa1 { common += 1 }
            i += 2
        }
        return pairs > 0 && common * 10 >= pairs * 9
    }
}

/// Decoded, coloured text ready for display. Built on a worker and never changed afterwards.
final class CodeDocument: @unchecked Sendable {
    static let maximumBytes = 128_000
    static let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
    let text: String
    let encoding: String
    let language: String
    let truncated: Bool
    let attributed: NSAttributedString
    /// UTF-16 offset at which each line starts.
    let lineStarts: [Int]
    var lineCount: Int { lineStarts.count }

    /// Returns nil when the bytes are not text.
    convenience init?(data: Data, path: String, truncated: Bool? = nil, strict: Bool = false) {
        let cut = truncated ?? (data.count > Self.maximumBytes)
        guard let decoded = TextDecoding.decode(Data(data.prefix(Self.maximumBytes)), truncated: cut, strict: strict) else { return nil }
        self.init(text: decoded.text, encoding: decoded.encoding, path: path, truncated: cut)
    }

    init(text: String, encoding: String, path: String, truncated: Bool) {
        self.text = text; self.encoding = encoding; self.truncated = truncated
        let detected = CodeLanguage.detect(path: path, text: text)
        language = detected?.name ?? "Plain text"
        let style = NSMutableParagraphStyle()
        style.tabStops = []; style.defaultTabInterval = 4 * ("0" as NSString).size(withAttributes: [.font: Self.font]).width
        let value = NSMutableAttributedString(string: text, attributes: [.font: Self.font, .foregroundColor: NSColor.labelColor, .paragraphStyle: style])
        if let detected { CodeHighlighter.colour(value, language: detected) }
        attributed = value
        var starts: [Int] = [], index = 0
        let string = text as NSString
        while index < string.length {
            starts.append(index)
            var end = 0
            string.getLineStart(nil, end: &end, contentsEnd: nil, for: NSRange(location: index, length: 0))
            index = max(end, index + 1)
        }
        lineStarts = starts
    }

    /// Zero-based line containing a UTF-16 offset.
    func line(at offset: Int) -> Int {
        var low = 0, high = lineStarts.count
        while low < high { let middle = (low + high) / 2; if lineStarts[middle] <= offset { low = middle + 1 } else { high = middle } }
        return max(0, low - 1)
    }

    static let maximumTerm = 200
    /// First line of selected or pasted text, or nil when there is nothing useful to look for.
    static func searchTerm(_ value: String) -> String? {
        let line = value.prefix(4_096).split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return line.utf16.count <= maximumTerm && line.contains(where: { !$0.isWhitespace }) ? line : nil
    }

    static let maximumMatches = 2_000
    func matches(_ query: String) -> [NSRange] {
        guard !query.isEmpty else { return [] }
        let string = text as NSString; var found: [NSRange] = [], from = 0
        while from < string.length, found.count < Self.maximumMatches {
            let range = string.range(of: query, options: .caseInsensitive, range: NSRange(location: from, length: string.length - from))
            guard range.location != NSNotFound, range.length > 0 else { break }
            found.append(range); from = NSMaxRange(range)
        }
        return found
    }
}
