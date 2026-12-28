import AppKit
import PDFKit
import UniformTypeIdentifiers

enum PreviewPayload {
    case markdown, image(CGImage), pdf(FileBackedPDF), text(CodeDocument), unsupported
    static func load(_ url: URL) throws -> PreviewPayload {
        try LocalFilePolicy.requireLocal(url)
        try Task<Never, Never>.checkCancellation()
        let v = try url.resourceValues(forKeys: [.contentTypeKey, .fileSizeKey])
        let size = v.fileSize ?? 0
        if isMarkdown(url) { return .markdown }
        if v.contentType?.conforms(to: .image) == true, size < 50_000_000, let cg = imageThumbnail(url, pixels: 1800) { return .image(cg) }
        if v.contentType?.conforms(to: .pdf) == true || url.pathExtension.lowercased() == "pdf" {
            return .pdf(try FileBackedPDF.load(url))
        }
        // macOS has no text type for many source files (.rs, .go, .kt, .env) or for names such as
        // README and Makefile, so unknown types are read too and shown only if they really are text.
        let isText = v.contentType?.conforms(to: .text) == true
        let unknown = v.contentType.map { $0.isDynamic || $0 == .data || $0.identifier == "public.unix-executable" } ?? true
        if isText || unknown || CodeLanguage.detect(path: url.path) != nil {
            let data = try LocalFilePolicy.read(url, maximum: CodeDocument.maximumBytes + 1)
            if let document = CodeDocument(data: data, path: url.path, strict: !isText) { return .text(document) }
        }
        return .unsupported
    }
}

struct EntryActions: SwiftUI.View {
    let url: URL
    var body: some SwiftUI.View {
        SwiftUI.Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        SwiftUI.Button("Copy Path") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(url.path, forType: .string) }
        SwiftUI.Button("Open in Default App") { NSWorkspace.shared.open(url) }
        SwiftUI.Button("Open With…") {
            let panel = NSOpenPanel(); panel.allowedContentTypes = [.application]; panel.prompt = "Choose App"
            if panel.runModal() == .OK, let app = panel.url { NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) }
        }
    }
}
import SwiftUI
