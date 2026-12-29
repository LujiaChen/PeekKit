import AppKit
import SwiftUI

@main struct CodeTests {
    @MainActor static func main() throws {
        var checks: [String: Bool] = [:]
        func check(_ name: String, _ value: Bool) { checks[name] = value; print("\(value ? "PASS" : "FAIL") \(name)") }
        func document(_ text: String, _ path: String) -> CodeDocument { CodeDocument(text: text, encoding: "UTF-8", path: path, truncated: false) }
        /// Token texts of one kind, in order.
        func found(_ text: String, _ path: String, _ kind: CodeToken) -> [String] {
            guard let language = CodeLanguage.detect(path: path, text: text) else { return ["no language"] }
            return CodeHighlighter.tokens(text, language: language).filter { $0.token == kind }.map { (text as NSString).substring(with: $0.range) }
        }

        // Detection
        let names = ["a.swift":"Swift","a.TSX":"TypeScript","a.mjs":"JavaScript","a.rs":"Rust","a.h":"C","a.mm":"Objective-C","a.yml":"YAML","dir/Makefile":"Makefile","Dockerfile.dev":"Dockerfile",".env.local":"Configuration",".zshrc":"Shell","Info.plist":"XML"]
        check("detectsLanguageFromName", names.allSatisfy { CodeLanguage.detect(path: $0.key)?.name == $0.value })
        check("detectsLanguageFromShebang", CodeLanguage.detect(path: "run", text: "#!/usr/bin/env python3\nx")?.name == "Python" && CodeLanguage.detect(path: "run", text: "#!/bin/zsh\n")?.name == "Shell" && CodeLanguage.detect(path: "run", text: "hello") == nil)

        // Lexing
        let swift = "@State let s = \"a \\\" // no\" // yes\n/* a /* b */ c */ var n = 0x1F\nlet t = \"\"\"\nlet \"x\"\n\"\"\"\nfor i in 1...3 {}"
        check("swiftTokens", found(swift, "a.swift", .comment) == ["// yes", "/* a /* b */ c */"] && found(swift, "a.swift", .string) == ["\"a \\\" // no\"", "\"\"\"\nlet \"x\"\n\"\"\""] && found(swift, "a.swift", .keyword) == ["@State", "let", "var", "let", "for", "in"] && found(swift, "a.swift", .number) == ["0x1F", "1", "3"])
        check("unterminatedStringEndsAtLine", found("x = \"open\ny = 'z'", "a.py", .string) == ["\"open", "'z'"])
        check("rustLifetimesAreNotStrings", found("fn f<'a,'b>(x: &'a str) { 'c'; '\\n'; '😀'; \"s\" }", "a.rs", .string) == ["'c'", "'\\n'", "'😀'", "\"s\""])
        check("shellHashInsideWordIsNotComment", found("echo ${#a} $# a#b # yes\n", "a.sh", .comment) == ["# yes"])
        check("shellHeredocEnds", found("cat <<'EOF' > f\ndon't\nEOF\nif true; then x=\"1\"; fi", "a.sh", .string) == ["'EOF'", "don't\n", "\"1\""] && found("cat <<'EOF' > f\ndon't\nEOF\nif", "a.sh", .keyword) == ["if"])
        check("jsonKeysAndValues", found("{\"a\": \"b\", \"c\" : [true, -1.5e3]}", "a.json", .key) == ["\"a\"", "\"c\""] && found("{\"a\": \"b\"}", "a.json", .string) == ["\"b\""])
        let yaml = "name: don't # note\n- key: \"v\"\nurl: http://x#y\n"
        check("yamlTokens", found(yaml, "a.yaml", .key) == ["name", "key", "url"] && found(yaml, "a.yaml", .string) == ["\"v\""] && found(yaml, "a.yaml", .comment) == ["# note"])
        check("sqlIsCaseInsensitive", found("SELECT a From t WHERE b = 'it''s' -- c", "a.sql", .keyword) == ["SELECT", "From", "WHERE"] && found("x -- c", "a.sql", .comment) == ["-- c"])
        let html = "<!-- <b> --><a href=\"x>y\">if 'text'</a>"
        check("markupTokens", found(html, "a.html", .comment) == ["<!-- <b> -->"] && found(html, "a.html", .keyword) == ["<a", "</a"] && found(html, "a.html", .key) == ["href"] && found(html, "a.html", .string) == ["\"x>y\""])

        // Every language must cope with awkward input: ordered, in-bounds tokens in linear time.
        let hostile = ["", "\"", "'", "\\", "/*", "<", "<!--", "<<", "<<EOF", "#", "@", "\n", "\r\n", "😀", "'😀", "\"\"\"", "`", "-", "--", "=", "a:", "1.", "\u{0}"]
        let paths = ["swift","js","ts","json","py","sh","c","cpp","m","cs","java","kt","go","rs","rb","php","css","scss","html","xml","yaml","toml","ini","sql","lua","mk","dockerfile"]
        var ordered = true, slowest = 0.0, slowestName = ""
        for path in paths {
            let language = CodeLanguage.named(path)!
            for piece in hostile {
                for text in [piece, "a" + piece, piece + "\nb", String(repeating: piece, count: piece.isEmpty ? 1 : 131_072 / piece.utf16.count)] {
                    let start = ProcessInfo.processInfo.systemUptime
                    let tokens = CodeHighlighter.tokens(text, language: language)
                    let spent = ProcessInfo.processInfo.systemUptime - start
                    if spent > slowest { slowest = spent; slowestName = "\(path) \(piece.debugDescription)" }
                    var end = 0
                    for item in tokens { ordered = ordered && item.range.location >= end && item.range.length > 0; end = NSMaxRange(item.range) }
                    ordered = ordered && end <= text.utf16.count
                }
            }
        }
        print("slowest lex: \(slowestName) \(Int(slowest * 1000)) ms")
        check("tokensAreOrderedAndInBounds", ordered)
        check("hostileInputStaysFast", slowest < 1)

        // Decoding
        let chinese = "// 中文注释，测试\nlet 名称 = \"你好\"\n"
        let gb = chinese.data(using: TextDecoding.gb18030)!
        let decodedGB = CodeDocument(data: gb, path: "a.swift", strict: true)
        check("gb18030Decoded", decodedGB?.text == chinese && decodedGB?.encoding == "GB18030")
        check("gb18030SplitCharacter", CodeDocument(data: Data(gb.prefix(4)), path: "a", truncated: true)?.text == "// " || CodeDocument(data: Data(gb.prefix(6)), path: "a", truncated: true)?.text.hasPrefix("// 中") == true)
        check("otherLegacyEncodingsNotGuessed", ["Überprüfung größer für Café".data(using: .isoLatin1)!, "これは日本語のテキストです。漢字も含みます".data(using: .shiftJIS)!].allSatisfy { CodeDocument(data: $0, path: "a.txt") == nil })
        check("utf8BOMRemoved", CodeDocument(data: Data([0xef,0xbb,0xbf]) + Data("{}".utf8), path: "a.json")?.text == "{}")
        check("binaryRejected", CodeDocument(data: Data([0x7f,0x45,0x4c,0x46,0,1,2]), path: "a", strict: true) == nil && CodeDocument(data: Data([1,2,3,4,5,6]), path: "a", strict: true) == nil)
        let cut = CodeDocument(data: Data(String(repeating: "你", count: 50_000).utf8), path: "a.txt")!
        check("limitDropsSplitCharacter", cut.truncated && cut.text.utf8.count == 127_998)
        check("invalidTailOfWholeFileRejected", CodeDocument(data: Data("abc".utf8) + Data([0xe4]), path: "a.txt") == nil)

        // Lines and find
        check("lineCounting", document("a\nb\r\nc\rd", "x").lineStarts == [0,2,5,7] && document("a\n", "x").lineCount == 1 && document("", "x").lineCount == 0)
        let lines = document("one\ntwo Two\nthree", "x")
        check("lineLookup", [0,3,4,12,99].map(lines.line(at:)) == [0,0,1,2,2])
        check("findIgnoresCase", lines.matches("TWO") == [NSRange(location:4,length:3), NSRange(location:8,length:3)] && lines.matches("").isEmpty && lines.matches("zzz").isEmpty)
        check("findIsBounded", document(String(repeating: "a", count: 9_000), "x").matches("a").count == CodeDocument.maximumMatches)

        // Viewer
        _ = NSApplication.shared
        let source = (1...400).map { "let value\($0) = \"\(String(repeating: "x", count: $0 == 200 ? 600 : 5))\"" }.joined(separator: "\n") + "\n"
        let code = document(source, "a.swift")
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        let view = CodeScrollView(document: code); view.frame = window.contentView!.bounds; window.contentView!.addSubview(view)
        view.setWraps(false); view.layoutSubtreeIfNeeded()
        let ruler = view.verticalRulerView as! LineNumberRuler
        check("viewerIsReadOnlyAndSelectable", !view.text.isEditable && view.text.isSelectable && view.text.string == source)
        check("rulerStartsAtOne", ruler.visibleLines().first?.number == 1 && ruler.visibleLines().count < 60)
        check("longLineScrollsWhenNotWrapped", { view.text.layoutManager!.ensureLayout(for: view.text.textContainer!); return view.text.frame.width > 2_000 }())
        let last = code.matches("value400")
        view.mark(last, current: 0)
        check("findScrollsToMatch", ruler.visibleLines().contains { $0.number == 400 })
        check("trailingNewlineIsNotNumbered", ruler.visibleLines().last?.number == 400)
        func background(_ range: NSRange) -> NSColor? { view.text.layoutManager!.temporaryAttribute(.backgroundColor, atCharacterIndex: range.location, effectiveRange: nil) as? NSColor }
        let several = code.matches("value39")
        view.mark(several, current: 1)
        check("matchesMarkedAndOldMarksCleared", background(last[0]) == nil && background(several[0]) != nil && background(several[1]) != background(several[0]))
        view.mark([], current: 0)
        check("marksRemoved", several.allSatisfy { background($0) == nil })
        view.setWraps(true); view.text.layoutManager!.ensureLayout(for: view.text.textContainer!)
        check("wrappingFitsWidth", view.text.frame.width <= view.contentSize.width + 1)
        view.text.scrollRangeToVisible(NSRange(location: code.lineStarts[198], length: 0)); view.text.scrollRangeToVisible(NSRange(location: code.lineStarts[202], length: 0))
        let wrapped = ruler.visibleLines().filter { (200...202).contains($0.number) }
        let gaps = zip(wrapped, wrapped.dropFirst()).map { $1.y - $0.y }
        check("wrappedLineNumberedOnce", wrapped.map(\.number) == [200,201,202] && gaps[0] > gaps[1] * 4)
        let other = document("x", "b.txt"); view.show(other)
        check("showingAnotherFileReplacesText", view.text.string == "x" && ruler.visibleLines().map(\.number) == [1])
        // The whole SwiftUI view: type in Find, then press Return for the next match.
        let hosted = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
        hosted.contentView = NSHostingView(rootView: CodeView(document: code))
        func descendants(_ view: NSView) -> [NSView] { view.subviews.flatMap { [$0] + descendants($0) } }
        func settle(_ condition: () -> Bool) { for _ in 0..<200 where !condition() { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) } }
        func parts() -> (field: NSTextField?, code: CodeScrollView?) { let all = descendants(hosted.contentView!); return (all.compactMap { $0 as? NSTextField }.first { $0.isEditable }, all.compactMap { $0 as? CodeScrollView }.first) }
        settle { parts().field != nil && parts().code != nil }
        if let field = parts().field, let shown = parts().code {
            hosted.makeFirstResponder(field)
            (field.currentEditor() as? NSTextView)?.insertText("VALUE39", replacementRange: NSRange(location: NSNotFound, length: 0))
            func visible(_ number: Int) -> Bool { (shown.verticalRulerView as! LineNumberRuler).visibleLines().contains { $0.number == number } }
            settle { visible(39) }
            check("typingInFindShowsFirstMatch", visible(39) && !visible(390))
            (field.currentEditor() as? NSTextView)?.insertNewline(nil)
            settle { visible(390) }
            check("returnMovesToNextMatch", visible(390))
        } else { check("typingInFindShowsFirstMatch", false) }
        // Quick Look version: no key press is needed or offered.
        hosted.contentView = NSHostingView(rootView: CodeView(document: code, canType: false))
        settle { parts().code != nil }
        if let shown = parts().code {
            check("quickLookHasNoTextField", parts().field == nil)
            func mark(_ range: NSRange) -> NSColor? { shown.text.layoutManager!.temporaryAttribute(.backgroundColor, atCharacterIndex: range.location, effectiveRange: nil) as? NSColor }
            let nines = code.matches("value39")
            shown.text.scrollRangeToVisible(nines[3]); let before = shown.contentView.bounds.origin
            shown.text.setSelectedRange(nines[3])
            settle { mark(nines[3]) != nil }
            check("selectingTextFindsEveryMatch", nines.allSatisfy { mark($0) != nil })
            check("selectedOccurrenceIsCurrent", mark(nines[3]) != mark(nines[2]) && mark(nines[2]) == mark(nines[0]))
            check("selectingDoesNotScroll", shown.contentView.bounds.origin == before)
            shown.text.setSelectedRange(NSRange(location: nines[3].location, length: 0)); RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            check("clickingKeepsSearch", mark(nines[0]) != nil)
        } else { check("quickLookHasNoTextField", false) }
        check("searchTermIsUsable", CodeDocument.searchTerm("a b\nc") == "a b" && CodeDocument.searchTerm(" \n") == nil && CodeDocument.searchTerm("") == nil && CodeDocument.searchTerm(String(repeating: "x", count: 201)) == nil)
        func rgb(_ token: CodeToken, _ name: NSAppearance.Name) -> CGFloat {
            var level: CGFloat = 0
            NSAppearance(named: name)!.performAsCurrentDrawingAppearance { let c = token.color.usingColorSpace(.sRGB)!; level = 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent }
            return level
        }
        check("coloursFollowAppearance", [CodeToken.keyword,.string,.number,.key].allSatisfy { rgb($0,.aqua) < 0.45 && rgb($0,.darkAqua) > 0.55 })

        // The largest preview: dense code and one very long line.
        func milliseconds(_ body: () -> Void) -> Int { let start = ProcessInfo.processInfo.systemUptime; body(); return Int((ProcessInfo.processInfo.systemUptime - start) * 1000) }
        var dense: CodeDocument!, long: CodeDocument!
        let prepare = milliseconds { dense = CodeDocument(data: Data(String(repeating: "let a=\"b\";if(1){}\n", count: 9_000).utf8), path: "a.js") }
        let prepareLong = milliseconds { long = CodeDocument(data: Data(String(repeating: "let a=\"b\";if(1){} ", count: 9_000).utf8), path: "a.min.js") }
        let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        var display: [Int] = []
        for value in [dense!, long!] { for wraps in [false, true] { display.append(milliseconds { view.show(value); view.setWraps(wraps); view.cacheDisplay(in: view.bounds, to: image) }) } }
        print("prepare dense/long: \(prepare)/\(prepareLong) ms; first display dense, dense wrapped, long, long wrapped: \(display) ms")
        check("largestPreviewPreparesQuickly", max(prepare, prepareLong) < 3_000)

        let passed = checks.values.allSatisfy { $0 }
        try JSONSerialization.data(withJSONObject: ["passed": passed, "checks": checks], options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        print("\(checks.values.filter { $0 }.count)/\(checks.count) passed")
        if !passed { exit(1) }
    }
}
