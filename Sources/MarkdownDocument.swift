import Foundation
import JavaScriptCore

enum MarkdownDocument {
    static let maximumBytes = 8 * 1024 * 1024
    private static let contextLock = NSLock()
    private static var cachedContexts: [URL: JSContext] = [:]

    private static func sharedContext(for bundle: Bundle) throws -> JSContext {
        if let existing = cachedContexts[bundle.bundleURL] { return existing }
        guard let library = bundle.url(forResource: "marked", withExtension: "js"),
              let highlighter = bundle.url(forResource: "code-highlight", withExtension: "js"),
              let renderer = bundle.url(forResource: "static-renderer", withExtension: "js"),
              let context = JSContext() else { throw NSError(domain: "PeekKit", code: 6) }
        var scriptError: String?
        context.exceptionHandler = { _, exception in scriptError = exception?.toString() }
        context.evaluateScript(try String(contentsOf: library, encoding: .utf8))
        context.evaluateScript(try String(contentsOf: highlighter, encoding: .utf8))
        context.evaluateScript(try String(contentsOf: renderer, encoding: .utf8))
        if let scriptError {
            throw NSError(domain: "PeekKit", code: 7, userInfo: [NSLocalizedDescriptionKey: scriptError])
        }
        cachedContexts[bundle.bundleURL] = context
        return context
    }

    static func read(_ url: URL) throws -> String {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = try LocalFilePolicy.read(url, maximum: maximumBytes + 1)
        guard data.count <= maximumBytes else {
            throw NSError(domain: "PeekKit", code: 1, userInfo: [NSLocalizedDescriptionKey: "This file is larger than 8 MB. Open it in your editor to read it."])
        }
        if data.starts(with: [0xff, 0xfe]) || data.starts(with: [0xfe, 0xff]),
           let text = String(data: data, encoding: .utf16) { return text }
        if let text = String(data: data, encoding: .utf8) { return text.replacingOccurrences(of: "\u{feff}", with: "") }
        throw NSError(domain: "PeekKit", code: 2, userInfo: [NSLocalizedDescriptionKey: "This file is not UTF-8 or UTF-16 text. Save it as UTF-8 in your editor and try again."])
    }

    static func html(source: String, bundle: Bundle) throws -> String {
        func resource(_ name: String, _ ext: String) throws -> String {
            guard let url = bundle.url(forResource: name, withExtension: ext) else {
                throw NSError(domain: "PeekKit", code: 3, userInfo: [NSLocalizedDescriptionKey: "A preview resource is missing: \(name).\(ext)"])
            }
            return try String(contentsOf: url, encoding: .utf8)
        }
        let nonce = UUID().uuidString
        let payload = Data(source.utf8).base64EncodedString()
        return try resource("preview", "html")
            .replacingOccurrences(of: "__NONCE__", with: nonce)
            .replacingOccurrences(of: "__CSS__", with: resource("preview", "css"))
            .replacingOccurrences(of: "__LIBRARIES__", with: resource("marked", "js") + "\n" + resource("purify", "js"))
            .replacingOccurrences(of: "__PAYLOAD__", with: payload)
            .replacingOccurrences(of: "__RENDERER__", with: resource("preview", "js"))
            .replacingOccurrences(of: "__BODY__", with: renderBody(source: source, bundle: bundle))
    }

    static func renderBody(source: String, bundle: Bundle) throws -> String {
        try Task<Never, Never>.checkCancellation()
        contextLock.lock()
        defer { contextLock.unlock() }
        let context = try sharedContext(for: bundle)
        var scriptError: String?
        let previousHandler = context.exceptionHandler
        context.exceptionHandler = { _, exception in scriptError = exception?.toString() }
        defer { context.exceptionHandler = previousHandler }
        guard let body = context.objectForKeyedSubscript("renderMarkdownSafely")?.call(withArguments: [source])?.toString(), scriptError == nil else {
            throw NSError(domain: "PeekKit", code: 7, userInfo: [NSLocalizedDescriptionKey: scriptError ?? "Could not render Markdown"])
        }
        return body
    }

    static func lexTokens(source: String, bundle: Bundle) throws -> [[String: Any]] {
        try Task<Never, Never>.checkCancellation()
        contextLock.lock()
        defer { contextLock.unlock() }
        let context = try sharedContext(for: bundle)
        var scriptError: String?
        let previousHandler = context.exceptionHandler
        context.exceptionHandler = { _, exception in scriptError = exception?.toString() }
        defer { context.exceptionHandler = previousHandler }
        guard let marked = context.objectForKeyedSubscript("marked"),
              let lexer = marked.objectForKeyedSubscript("lexer"),
              let result = lexer.call(withArguments: [source, ["gfm": true]]),
              scriptError == nil,
              let tokens = result.toArray() as? [[String: Any]] else {
            throw NSError(domain: "PeekKit", code: 7, userInfo: [NSLocalizedDescriptionKey: scriptError ?? "Could not parse Markdown"])
        }
        return tokens
    }

    static func quickLookHTML(source: String, bundle: Bundle) throws -> String {
        let body = try renderBody(source: source, bundle: bundle)
        guard let stylesheet = bundle.url(forResource: "preview", withExtension: "css") else { throw CocoaError(.fileNoSuchFile) }
        let css = try String(contentsOf: stylesheet, encoding: .utf8)
        let escaped = source.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        return """
        <!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:; base-uri 'none'; form-action 'none'">
        <style>\(css) details{font-size:12px;color:var(--muted);margin-bottom:26px}summary{cursor:pointer}details pre{margin-top:14px;max-height:50vh;overflow:auto}article{margin-top:20px}</style>
        </head><body><main><details><summary>View Markdown source</summary><pre>\(escaped)</pre></details><article>\(body.isEmpty ? "<p id=empty>This Markdown file is empty.</p>" : body)</article></main></body></html>
        """
    }
}
