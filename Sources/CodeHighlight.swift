import AppKit

/// Lexical description of a language: enough to colour comments, strings, numbers and keywords.
/// This is not a parser and never evaluates the file.
struct CodeLanguage {
    enum Quotes { case code, config, shell, markup }
    let name: String
    var line: [String] = []
    var block: [(open: String, close: String)] = []
    var nestedBlocks = false
    /// Delimiters that may span lines, longest first. All other quotes end at the line break.
    var multiline: [String] = []
    var single = "\"'"
    var escapes = true
    var quotes = Quotes.code
    /// Prefixes that turn the following word into a keyword, such as `#include` or `@State`.
    var sigils = ""
    /// Character that ends a key at the start of a line in configuration files.
    var keyEnds = ""
    var caseInsensitive = false
    var keywords: Set<String> = []

    static func named(_ alias: String) -> CodeLanguage? { aliases[alias.lowercased()].flatMap { all[$0] } }

    /// Known file names win over extensions; a `#!` line is the last resort.
    static func detect(path: String, text: String = "") -> CodeLanguage? {
        let file = (path as NSString).lastPathComponent.lowercased()
        if let id = fileNames[file] { return all[id] }
        if file.hasPrefix("dockerfile.") { return all["dockerfile"] }
        if file.hasPrefix(".env.") { return all["ini"] }
        let ext = (file as NSString).pathExtension
        if !ext.isEmpty { return named(ext) }
        guard text.hasPrefix("#!") else { return nil }
        let first = text.prefix(200).prefix { !$0.isNewline }.lowercased()
        for (needle, id) in [("python","python"),("node","javascript"),("ruby","ruby"),("php","php"),("lua","lua"),("swift","swift"),("sh","shell")] where first.contains(needle) { return all[id] }
        return nil
    }

    private static func words(_ value: String) -> Set<String> { Set(value.split(separator: " ").map(String.init)) }
    private static let slashes = ["//"]
    private static let stars = [(open: "/*", close: "*/")]
    private static let javascript = words("async await break case catch class const continue debugger default delete do else export extends false finally for from function get if import in instanceof let new null of return set static super switch this throw true try typeof undefined var void while with yield")
    private static let c = words("auto bool break case char const continue default do double else enum extern false float for goto if inline int long nil NULL register return short signed sizeof static struct switch true typedef union unsigned void volatile while")
    private static let all: [String: CodeLanguage] = [
        "swift": CodeLanguage(name: "Swift", line: slashes, block: stars, nestedBlocks: true, multiline: ["\"\"\""], single: "\"", sigils: "@#", keywords: words("actor any as associatedtype async await break case catch class continue convenience default defer deinit do dynamic else enum extension fallthrough false fileprivate final for func get guard if import in indirect init inout internal is isolated lazy let mutating nil nonisolated nonmutating open operator override private protocol public repeat required rethrows return self Self set some static struct subscript super switch throw throws true try typealias unowned var weak where while")),
        "javascript": CodeLanguage(name: "JavaScript", line: slashes, block: stars, multiline: ["`"], sigils: "@", keywords: javascript),
        "typescript": CodeLanguage(name: "TypeScript", line: slashes, block: stars, multiline: ["`"], sigils: "@", keywords: javascript.union(words("abstract any as asserts boolean declare enum implements infer interface is keyof module namespace never number object private protected public readonly satisfies string symbol type unknown"))),
        "json": CodeLanguage(name: "JSON", line: slashes, block: stars, single: "\"", keyEnds: ":", keywords: words("true false null")),
        "python": CodeLanguage(name: "Python", line: ["#"], multiline: ["\"\"\"", "'''"], sigils: "@", keywords: words("False None True and as assert async await break case class continue def del elif else except finally for from global if import in is lambda match nonlocal not or pass raise return self try while with yield")),
        "shell": CodeLanguage(name: "Shell", line: ["#"], multiline: ["\"", "'"], single: "", quotes: .shell, keywords: words("alias break case continue do done elif else esac eval exec exit export false fi for function if in local readonly return select set shift source then trap true unset until while")),
        "c": CodeLanguage(name: "C", line: slashes, block: stars, sigils: "#", keywords: c),
        "cpp": CodeLanguage(name: "C++", line: slashes, block: stars, sigils: "#", keywords: c.union(words("alignas alignof catch class concept consteval constexpr constinit co_await co_return co_yield decltype delete explicit export final friend import module mutable namespace new noexcept nullptr operator override private protected public requires static_assert static_cast template this throw try typename using virtual"))),
        "objc": CodeLanguage(name: "Objective-C", line: slashes, block: stars, sigils: "#@", keywords: c.union(words("BOOL Class id IBAction IBOutlet instancetype NO nonnull nullable SEL self super YES"))),
        "csharp": CodeLanguage(name: "C#", line: slashes, block: stars, multiline: ["\"\"\""], sigils: "#", keywords: words("abstract as async await base bool break byte case catch char class const continue decimal default delegate do double else enum event explicit extern false finally float for foreach get if implicit in init int interface internal is lock long namespace new null object operator out override params private protected public readonly record ref return sealed set short static string struct switch this throw true try typeof uint ulong using var virtual void volatile when where while yield")),
        "java": CodeLanguage(name: "Java", line: slashes, block: stars, multiline: ["\"\"\""], sigils: "@", keywords: words("abstract assert boolean break byte case catch char class const continue default do double else enum extends false final finally float for if implements import instanceof int interface long native new null package permits private protected public record return sealed short static strictfp super switch synchronized this throw throws transient true try var void volatile while yield")),
        "kotlin": CodeLanguage(name: "Kotlin", line: slashes, block: stars, nestedBlocks: true, multiline: ["\"\"\""], sigils: "@", keywords: words("abstract actual annotation as break by catch class companion const constructor continue crossinline data do else enum expect external false final finally for fun get if import in infix init inline inner interface internal is lateinit noinline null object open operator out override package private protected public reified return sealed set super suspend tailrec this throw true try typealias val var vararg when where while")),
        "go": CodeLanguage(name: "Go", line: slashes, block: stars, multiline: ["`"], keywords: words("any bool break byte case chan const continue default defer else error fallthrough false float32 float64 for func go goto if import int int32 int64 interface iota map nil package range return rune select string struct switch true type uint uint32 uint64 var")),
        "rust": CodeLanguage(name: "Rust", line: slashes, block: stars, nestedBlocks: true, multiline: ["\""], single: "", keywords: words("as async await bool break char const continue crate dyn else enum extern f32 f64 false fn for i32 i64 if impl in let loop match mod move mut pub ref return Self self static str struct super trait true type u32 u64 u8 union unsafe use usize where while")),
        "ruby": CodeLanguage(name: "Ruby", line: ["#"], block: [(open: "\n=begin", close: "\n=end")], keywords: words("alias and begin break case class def defined? do else elsif end ensure extend false for if in include module next nil not or private protected public redo require require_relative rescue retry return self super then true undef unless until when while yield")),
        "php": CodeLanguage(name: "PHP", line: ["//", "#"], block: stars, multiline: ["\"", "'"], single: "", keywords: words("abstract array as break callable case catch class clone const continue declare default do echo else elseif empty enum extends false final finally fn for foreach function global if implements include instanceof interface isset match namespace new null private protected public readonly require require_once return static switch this throw trait true try use var while yield")),
        "css": CodeLanguage(name: "CSS", block: stars, sigils: "@", keywords: words("important inherit initial none auto")),
        "scss": CodeLanguage(name: "SCSS", line: slashes, block: stars, sigils: "@", keywords: words("important inherit initial none auto")),
        "html": CodeLanguage(name: "HTML", quotes: .markup),
        "xml": CodeLanguage(name: "XML", quotes: .markup),
        "yaml": CodeLanguage(name: "YAML", line: ["#"], quotes: .config, keyEnds: ":", keywords: words("true false null yes no on off")),
        "toml": CodeLanguage(name: "TOML", line: ["#"], multiline: ["\"\"\"", "'''"], quotes: .config, keyEnds: "=", keywords: words("true false")),
        "ini": CodeLanguage(name: "Configuration", line: ["#", ";"], quotes: .config, keyEnds: "=", keywords: words("true false yes no on off")),
        "sql": CodeLanguage(name: "SQL", line: ["--"], block: stars, multiline: ["'"], single: "\"", escapes: false, caseInsensitive: true, keywords: words("add all alter and as asc begin between by cascade case check column commit constraint create cross database default delete desc distinct drop else end exists foreign from full group having if in index inner insert into is join key left like limit not null offset on or order outer primary references returning right rollback select set table then transaction trigger union unique update using values view when where with")),
        "lua": CodeLanguage(name: "Lua", line: ["--"], block: [(open: "--[[", close: "]]")], keywords: words("and break do else elseif end false for function goto if in local nil not or repeat return then true until while")),
        "makefile": CodeLanguage(name: "Makefile", line: ["#"], quotes: .config, keywords: words("define else endef endif export ifdef ifeq ifndef ifneq include override unexport")),
        "dockerfile": CodeLanguage(name: "Dockerfile", line: ["#"], quotes: .config, keywords: words("ADD ARG AS CMD COPY ENTRYPOINT ENV EXPOSE FROM HEALTHCHECK LABEL ONBUILD RUN SHELL STOPSIGNAL USER VOLUME WORKDIR")),
    ]
    private static let aliases: [String: String] = {
        var result: [String: String] = [:]
        for (id, names) in [
            "swift": "swift swiftinterface", "javascript": "javascript js jsx mjs cjs", "typescript": "typescript ts tsx mts cts",
            "json": "json jsonc json5 geojson webmanifest ipynb", "python": "python py pyi pyw", "shell": "shell sh bash zsh ksh command",
            "c": "c h", "cpp": "cpp c++ cc cxx hpp hh hxx metal", "objc": "objc objective-c m mm", "csharp": "csharp c# cs", "java": "java",
            "kotlin": "kotlin kt kts", "go": "go golang", "rust": "rust rs", "ruby": "ruby rb gemspec podspec rake", "php": "php",
            "css": "css", "scss": "scss less", "html": "html htm xhtml vue svelte", "xml": "xml plist svg xsl xsd storyboard xib entitlements rss atom",
            "yaml": "yaml yml", "toml": "toml", "ini": "ini conf cfg env properties editorconfig service", "sql": "sql",
            "lua": "lua", "makefile": "makefile make mk", "dockerfile": "dockerfile",
        ] { for name in names.split(separator: " ") { result[String(name)] = id } }
        return result
    }()
    private static let fileNames = [
        "makefile": "makefile", "gnumakefile": "makefile", "dockerfile": "dockerfile", "containerfile": "dockerfile",
        "gemfile": "ruby", "podfile": "ruby", "rakefile": "ruby", "fastfile": "ruby", "brewfile": "ruby", "package.resolved": "json",
        ".bashrc": "shell", ".bash_profile": "shell", ".profile": "shell", ".zshrc": "shell", ".zprofile": "shell", ".zshenv": "shell",
        ".gitignore": "ini", ".gitattributes": "ini", ".gitconfig": "ini", ".gitmodules": "ini", ".dockerignore": "ini", ".npmrc": "ini",
        ".editorconfig": "ini", ".env": "ini", ".prettierrc": "json", ".eslintrc": "json", ".babelrc": "json", ".swiftlint.yml": "yaml",
        "cargo.lock": "toml", "poetry.lock": "toml",
    ]
}

enum CodeToken: Equatable {
    case keyword, string, comment, number, key

    /// Dynamic colours, so an open preview follows a light/dark switch.
    var color: NSColor {
        switch self {
        case .keyword: return Self.keywordColor
        case .string: return Self.stringColor
        case .number: return Self.numberColor
        case .key: return Self.keyColor
        case .comment: return .secondaryLabelColor
        }
    }
    private static let keywordColor = dynamic((0.56, 0.24, 0.70), (0.82, 0.58, 0.95))
    private static let stringColor = dynamic((0.12, 0.45, 0.22), (0.52, 0.82, 0.56))
    private static let numberColor = dynamic((0.62, 0.36, 0.02), (0.92, 0.70, 0.36))
    private static let keyColor = dynamic((0.05, 0.38, 0.70), (0.48, 0.74, 0.98))
    private static func dynamic(_ light: (CGFloat, CGFloat, CGFloat), _ dark: (CGFloat, CGFloat, CGFloat)) -> NSColor {
        NSColor(name: nil) { appearance in
            let c = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1)
        }
    }
}

enum CodeHighlighter {
    /// Single forward pass over UTF-16, so ranges apply directly to attributed text.
    static func tokens(_ text: String, language: CodeLanguage) -> [(range: NSRange, token: CodeToken)] {
        var lexer = Lexer(source: Array(text.utf16), language: language)
        if language.quotes == .markup { lexer.markup() } else { lexer.code() }
        return lexer.result
    }

    static func colour(_ text: NSMutableAttributedString, language: CodeLanguage) {
        text.beginEditing()
        for item in tokens(text.string, language: language) { text.addAttribute(.foregroundColor, value: item.token.color, range: item.range) }
        text.endEditing()
    }

    private struct Lexer {
        typealias Unit = UInt16
        let source: [Unit]
        let language: CodeLanguage
        var result: [(range: NSRange, token: CodeToken)] = []
        var i = 0

        init(source: [Unit], language: CodeLanguage) { self.source = source; self.language = language }

        static let newline: Unit = 10, carriage: Unit = 13, backslash: Unit = 92, apostrophe: Unit = 39, quote: Unit = 34
        func isBreak(_ u: Unit) -> Bool { u == Self.newline || u == Self.carriage }
        func isSpace(_ u: Unit) -> Bool { u == 32 || u == 9 || isBreak(u) }
        func isDigit(_ u: Unit) -> Bool { u >= 48 && u <= 57 }
        func isLetter(_ u: Unit) -> Bool { (u >= 65 && u <= 90) || (u >= 97 && u <= 122) || u == 95 || u == 36 || u >= 128 }
        func isWord(_ u: Unit) -> Bool { isLetter(u) || isDigit(u) }
        func matches(_ value: [Unit], at index: Int) -> Bool {
            guard index + value.count <= source.count else { return false }
            for k in 0..<value.count where source[index + k] != value[k] { return false }
            return true
        }
        mutating func add(_ begin: Int, _ token: CodeToken) {
            if i > begin { result.append((NSRange(location: begin, length: i - begin), token)) }
        }
        mutating func skipLine() { while i < source.count, !isBreak(source[i]) { i += 1 } }
        /// Moves past `close`, or to the end of the file when it is missing.
        mutating func skip(through close: [Unit], reopening open: [Unit]? = nil) {
            var depth = 1
            while i < source.count {
                if let open, matches(open, at: i) { depth += 1; i += open.count; continue }
                if matches(close, at: i) { i += close.count; depth -= 1; if depth == 0 { return }; continue }
                i += 1
            }
        }
        mutating func string(_ close: [Unit], multiline: Bool, escapes: Bool) {
            i += close.count
            while i < source.count {
                if escapes, source[i] == Self.backslash { i = min(i + 2, source.count); continue }
                if matches(close, at: i) { i += close.count; return }
                if !multiline, isBreak(source[i]) { return }
                i += 1
            }
        }

        mutating func code() {
            let line = language.line.map { Array($0.utf16) }
            let block = language.block.map { (Array($0.open.utf16), Array($0.close.utf16)) }
            let multiline = language.multiline.map { Array($0.utf16) }
            let single = Array(language.single.utf16), sigils = Array(language.sigils.utf16), keyEnd = language.keyEnds.utf16.first
            let config = language.quotes == .config, shell = language.quotes == .shell, rust = language.name == "Rust", json = language.name == "JSON"
            var lineStart = true, heredoc: [Unit]?
            while i < source.count {
                let begin = i, u = source[i]
                let previous: Unit? = i > 0 ? source[i - 1] : nil
                if let (open, close) = block.first(where: { matches($0.0, at: begin) }) {
                    i += open.count; skip(through: close, reopening: language.nestedBlocks ? open : nil); add(begin, .comment); lineStart = false; continue
                }
                // In shell and configuration files `#` starts a comment only at a word boundary.
                if line.contains(where: { matches($0, at: begin) }), !(config || shell) || previous == nil || isSpace(previous!) || (shell && previous == 59) {
                    skipLine(); add(begin, .comment); continue
                }
                if isBreak(u) {
                    lineStart = true; i += 1
                    if let end = heredoc { heredoc = nil; let body = i; skipHeredoc(end); add(body, .string) }
                    continue
                }
                if isSpace(u) { i += 1; continue }
                if lineStart, config, let keyEnd, let end = configKey(keyEnd) { i = end; add(begin, .key); lineStart = false; continue }
                if !(lineStart && config && u == 45) { lineStart = false }
                if shell, heredoc == nil, u == 60, let word = heredocWord() { heredoc = word }
                if shell, u == Self.backslash { i = min(i + 2, source.count); continue }
                // `don't` in plain configuration text is not the start of a string.
                let quotable = !config || previous == nil || !isWord(previous!)
                if quotable, let delimiter = multiline.first(where: { matches($0, at: begin) }) {
                    let raw = !language.escapes || (shell && u == Self.apostrophe) || (language.name == "Go")
                    string(delimiter, multiline: true, escapes: !raw); add(begin, .string); continue
                }
                if quotable, single.contains(u) {
                    string([u], multiline: false, escapes: language.escapes)
                    add(begin, json && isJSONKey() ? .key : .string); continue
                }
                if rust, u == Self.apostrophe {
                    // A character literal closes; a lifetime such as 'a does not.
                    if begin + 1 < source.count, source[begin + 1] == Self.backslash { string([u], multiline: false, escapes: true); add(begin, .string) }
                    else if let end = [begin + 1 < source.count && (0xd800...0xdbff).contains(source[begin + 1]) ? begin + 3 : begin + 2].first(where: { $0 < source.count && source[$0] == u }) { i = end + 1; add(begin, .string) }
                    else { i += 1 }
                    continue
                }
                if sigils.contains(u), begin + 1 < source.count, isLetter(source[begin + 1]) {
                    i += 1; while i < source.count, isWord(source[i]) { i += 1 }
                    add(begin, .keyword); continue
                }
                if isLetter(u) {
                    while i < source.count, isWord(source[i]) { i += 1 }
                    let word = String(decoding: source[begin..<i], as: UTF16.self)
                    if language.keywords.contains(language.caseInsensitive ? word.lowercased() : word) { add(begin, .keyword) }
                    continue
                }
                if isDigit(u) {
                    i += 1
                    while i < source.count, isWord(source[i]) || (source[i] == 46 && i + 1 < source.count && isDigit(source[i + 1])) { i += 1 }
                    add(begin, .number); continue
                }
                i += 1
            }
        }
        /// Terminator named by `<<WORD`, `<<-WORD` or `<<'WORD'` at the current position; `<<<` is not a heredoc.
        func heredocWord() -> [Unit]? {
            guard matches([60, 60], at: i), !(i > 0 && source[i - 1] == 60), i + 2 < source.count, source[i + 2] != 60 else { return nil }
            var j = i + 2
            if source[j] == 45 { j += 1 }
            while j < source.count, source[j] == 32 { j += 1 }
            if j < source.count, [Self.quote, Self.apostrophe, Self.backslash].contains(source[j]) { j += 1 }
            guard j < source.count, isLetter(source[j]) else { return nil }
            let start = j
            while j < source.count, isWord(source[j]) { j += 1 }
            return Array(source[start..<j])
        }
        /// Stops at the line that holds only the terminator, or at the end of the file.
        mutating func skipHeredoc(_ end: [Unit]) {
            while i < source.count {
                var j = i
                while j < source.count, source[j] == 9 { j += 1 }
                if matches(end, at: j), j + end.count == source.count || isBreak(source[j + end.count]) { return }
                skipLine()
                if i < source.count { i += 1 }
            }
        }
        func isJSONKey() -> Bool {
            var j = i
            while j < source.count, isSpace(source[j]) { j += 1 }
            return j < source.count && source[j] == 58
        }
        /// End of a `key:` or `key =` at the current position. Looks at most 200 characters ahead.
        func configKey(_ end: Unit) -> Int? {
            var j = i, last = i
            let limit = min(source.count, i + 200)
            while j < limit {
                let u = source[j]
                if u == end { return last > i && (end != 58 || j + 1 == source.count || isSpace(source[j + 1])) ? last : nil }
                if isBreak(u) || u == 35 || (j == i && (u == Self.quote || u == Self.apostrophe || u == 91 || u == 123 || (u == 45 && j + 1 < source.count && isSpace(source[j + 1])))) { return nil }
                j += 1
                if !isSpace(u) { last = j }
            }
            return nil
        }
        mutating func markup() {
            let open = Array("<!--".utf16), close = Array("-->".utf16)
            while i < source.count {
                let begin = i
                if matches(open, at: i) { i += open.count; skip(through: close); add(begin, .comment); continue }
                guard source[i] == 60, i + 1 < source.count, isLetter(source[i + 1]) || [47, 33, 63].contains(source[i + 1]) else { i += 1; continue }
                i += 2
                while i < source.count, isWord(source[i]) || [45, 46, 58].contains(source[i]) { i += 1 }
                add(begin, .keyword)
                while i < source.count, source[i] != 62 {
                    let start = i, u = source[i]
                    if u == Self.quote || u == Self.apostrophe { string([u], multiline: true, escapes: false); add(start, .string) }
                    else if isLetter(u) { while i < source.count, isWord(source[i]) || [45, 46, 58].contains(source[i]) { i += 1 }; add(start, .key) }
                    else if u == 60 { break }
                    else { i += 1 }
                }
                if i < source.count, source[i] == 62 { i += 1 }
            }
        }
    }
}
