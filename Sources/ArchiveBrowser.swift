import SwiftUI
import ImageIO
import PDFKit
import os

/// Identifies one load of an archive. Retrying must change the identity even when nothing was
/// cancelled, otherwise SwiftUI sees the same task and does not run it again.
struct ArchiveLoadState: Equatable {
    private(set) var cancelled = false
    private(set) var attempt = 0
    mutating func cancel() { cancelled = true }
    mutating func retry() { cancelled = false; attempt += 1 }
    func taskID(for url: URL) -> String { "\(url.absoluteString)|\(cancelled)|\(attempt)" }
}

struct ArchiveBrowser: View {
    let url: URL
    var embedded: Bool = false
    var canType = PreviewHost.deliversKeys
    @State private var load = ArchiveLoadState()
    @FocusState private var browserFocused: Bool
    @State private var session: ArchiveReader.ArchiveSession?
    private var listing: ArchiveListing? { session?.listing }
    @State private var error: String?
    @State private var current = ""
    @State private var query = ""
    @State private var type: String?
    @State private var types: [FileType] = []
    private var filter: NameFilter { NameFilter(query: query, type: type) }
    @State private var sort = "Name"
    @AppStorage("archiveTree") private var tree = true
    @State private var expanded: Set<String> = []
    @State private var rows: [ArchiveItem] = []
    @State private var selected: ArchiveItem?
    @State private var focused: String?
    private var presentationID: String { [url.absoluteString,current,query,type ?? "*",sort,String(tree),expanded.sorted().joined(separator:"|"),String(listing?.items.count ?? -1)].joined(separator:"|") }
    var body: some View {
        VStack(spacing:12) {
            toolbar
            ZStack {
                if let listing {
                    VStack(spacing:12) {
                        HStack {
                            Image(systemName:"magnifyingglass")
                            if canType { TextField("Search archive paths",text:$query).textFieldStyle(.roundedBorder) }
                            else { TypeFilterBar(query:$query,type:$type,types:types,noun:"name or path") }
                        }
                        Text("\(listing.format) · \(fileSize(Int64(listing.compressedBytes))) archive · \(listing.items.count) nodes").font(.caption).foregroundStyle(.secondary)
                        contentRows
                        HStack { Button("Archive root") { current = "" }; Text(current).lineLimit(1); Spacer(); Text("Uncompressed sizes · no disk extraction").foregroundStyle(.secondary) }.font(.caption)
                    }
                    .opacity(selected == nil ? 1 : 0)
                    .allowsHitTesting(selected == nil)
                    .accessibilityHidden(selected != nil)
                } else if let error {
                    VStack(spacing:12) {
                        ContentUnavailableView("Unable to read archive",systemImage:"archivebox",description:Text(error))
                        Button("Retry") { load.retry() }
                    }
                } else {
                    VStack { ProgressView("Validating archive…"); Button("Cancel") { load.cancel() }; Spacer() }
                }
                if let selected {
                    ArchiveEntryPreview(url:url,entry:selected,cachedData:session?.entries[selected.path]).id(selected.path)
                        .background(Color(nsColor:.windowBackgroundColor))
                }
            }
        }.padding(16).frame(minWidth:600,maxWidth:.infinity,minHeight:400,maxHeight:.infinity).background(Color(nsColor:.windowBackgroundColor))
        .onChange(of:url) { load = ArchiveLoadState() }
        .task(id:load.taskID(for:url)) {
            session = nil; error = nil; selected = nil; rows = []; current = ""; expanded = []; focused = nil; query = ""; type = nil; types = []
            if load.cancelled { error = "Archive reading cancelled"; return }
            let worker = Task.detached(priority:.userInitiated) { () -> (ArchiveReader.ArchiveSession,[FileType]) in
                let session = try ArchiveReader.openSession(url)
                return (session,FileType.counts(session.listing.items.filter { !$0.directory }.map(\.path)))
            }
            do {
                let (value,found) = try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
                if !Task.isCancelled {
                    Logger(subsystem:"com.lukechen.peekkit",category:"Archive").notice("Archive ready: \(value.listing.items.count) nodes in \(Bundle.main.bundleIdentifier ?? "unknown", privacy:.public)")
                    session = value; types = found
                    if CommandLine.arguments.contains("--tree-demo") { tree = true; expanded = Set(value.listing.items.filter(\.directory).map(\.path)) }
                    if CommandLine.arguments.contains("--directory-demo") { tree = false }
                    if (value.listing.format == "GZip" || value.listing.format == "BZip2"), value.listing.items.count == 1, !value.listing.items[0].directory {
                        selected = value.listing.items[0]
                    }
                }
            }
            catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        .task(id: presentationID) {
            let items = listing?.items ?? []; let root = current; let filter = filter; let mode = tree; let open = expanded; let ordering = sort
            let worker = Task.detached { () -> [ArchiveItem] in
            let matching = items.filter { item in
                if filter.isActive { return filter.includes(item.path,isFolder:item.directory) }
                if !mode { return item.parent == root }
                let parts = item.path.split(separator:"/")
                return (1..<parts.count).allSatisfy { open.contains(parts.prefix($0).joined(separator:"/")) }
            }
            if mode { return ArchiveOrdering.tree(matching) }
            return matching.sorted { a,b in
                if a.directory != b.directory { return a.directory }
                if ordering == "Size", a.size != b.size { return a.size > b.size }
                if ordering == "Modified", a.modified != b.modified { return (a.modified ?? .distantPast) > (b.modified ?? .distantPast) }
                if ordering == "Type", (a.path as NSString).pathExtension != (b.path as NSString).pathExtension { return (a.path as NSString).pathExtension < (b.path as NSString).pathExtension }
                return a.path.localizedStandardCompare(b.path) == .orderedAscending
            } }
            let result = await withTaskCancellationHandler(operation:{await worker.value},onCancel:{worker.cancel()}); if !Task.isCancelled { rows = result }
        }
        .onDisappear { session = nil; rows = []; selected = nil; expanded = []; focused = nil }
    }
    private var toolbar: some View {
        HStack {
            Button { if selected != nil { selected = nil } else { current = (current as NSString).deletingLastPathComponent } } label: { Image(systemName:"chevron.left") }.disabled(selected == nil && current.isEmpty).accessibilityLabel("Back")
            if !embedded {
                Image(systemName:"archivebox.fill").foregroundStyle(.blue)
                Text(url.lastPathComponent).font(.headline).lineLimit(1)
            }
            Spacer()
            Toggle("Tree",isOn:$tree).toggleStyle(.button)
            Picker("Sort",selection:$sort) { ForEach(["Name","Size","Type","Modified"],id:\.self) { Text($0) } }.frame(width:125).disabled(tree).help("Field sorting is available in directory view")
        }
    }
    private var contentRows: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing:2) {
                    ForEach(rows) { item in
                        HStack {
                            if tree && item.directory { Button { if !expanded.insert(item.path).inserted { expanded.remove(item.path) } } label: { Image(systemName:expanded.contains(item.path) ? "chevron.down" : "chevron.right") }.accessibilityLabel("Expand or collapse " + item.name).buttonStyle(.plain) }
                            Button { open(item) } label: {
                                HStack {
                                    Image(systemName:item.link != nil ? "link" : item.directory ? "folder.fill" : "doc").foregroundStyle(.blue)
                                    Text(filter.isActive ? item.path : item.name).lineLimit(1)
                                    if let target = item.link { Text("→ "+target).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
                                    Spacer()
                                    if !tree && sort == "Modified" {
                                        Text(item.modified?.formatted(date:.abbreviated,time:.shortened) ?? "—").font(.caption).foregroundStyle(.secondary).frame(width:140,alignment:.trailing)
                                    }
                                    Text(item.link != nil ? "Link" : item.directory ? "Folder" : (item.name as NSString).pathExtension.uppercased()).foregroundStyle(.secondary)
                                    Text(item.directory || item.link != nil ? "—" : fileSize(item.size)).monospacedDigit().frame(width:90,alignment:.trailing)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain).help(item.link != nil ? "Links are listed but not opened" : item.path)
                        }.padding(.leading, tree && !filter.isActive ? CGFloat(item.path.split(separator:"/").count-1)*14 : 0).padding(7)
                         .background(focused == item.path ? Color.accentColor.opacity(0.15) : .clear).id(item.path)
                    }
                    if rows.isEmpty { Text(filter.isActive ? "No matches" : "This archive directory is empty").foregroundStyle(.secondary).padding() }
                }
            }.focusable().focused($browserFocused).onAppear { browserFocused = true }.onMoveCommand { direction in
                if direction == .left {
                    if tree, let focused { if expanded.contains(focused) { expanded.remove(focused) } else { self.focused = (focused as NSString).deletingLastPathComponent } }
                    else { current = (current as NSString).deletingLastPathComponent }
                    return
                }
                let index = rows.firstIndex{$0.path == focused} ?? -1
                if direction == .right, index >= 0 { let item = rows[index]; if tree && item.directory && !expanded.contains(item.path) { expanded.insert(item.path) } else { open(item) }; return }
                guard !rows.isEmpty else { return }
                focused = rows[max(0,min(rows.count-1,index + (direction == .up ? -1 : 1)))].path
            }.onKeyPress(.return) { if let item = rows.first(where:{$0.path == focused}) { open(item) }; return .handled }
             .onChange(of:focused) { _,value in if let value { proxy.scrollTo(value) } }
        }
    }
    private func open(_ item: ArchiveItem) {
        focused = item.path
        if item.link != nil { return }
        if item.directory {
            if tree {
                if !expanded.insert(item.path).inserted { expanded.remove(item.path) }
            } else {
                current = item.path; query = ""; type = nil
            }
        } else {
            selected = item
        }
    }
}
/// Finished preview handed from the decoding worker to the view; never changed after creation.
private struct ArchiveEntryContent: @unchecked Sendable {
    var code: CodeDocument?
    var formatted: NSAttributedString?
    var image: CGImage?
    var pdf: PDFDocument?
}
struct ArchiveEntryPreview: View {
    let url: URL
    let entry: ArchiveItem
    var cachedData: Data? = nil
    @State private var text: CodeDocument?
    @State private var message: String?
    @State private var image: NSImage?
    @State private var pdf: PDFDocument?
    @State private var rendered: NSAttributedString?
    @State private var showSource = false
    var body: some View {
        VStack(alignment:.leading) {
            Text(entry.path).font(.headline).textSelection(.enabled)
            Text("\(fileSize(entry.size)) uncompressed · \(entry.modified?.formatted() ?? "Date unavailable")").font(.caption).textSelection(.enabled)
            if let image { Image(nsImage:image).resizable().scaledToFit() }
            else if let pdf { PDFContent(document:pdf) }
            else if let rendered, !showSource { NativeMarkdownText(content:rendered) }
            else if let text { CodeView(document:text) }
            else if let message { Text(message).foregroundStyle(.secondary).textSelection(.enabled) }
            else { ProgressView("Reading entry…") }
            if rendered != nil { Toggle("View Markdown source",isOn:$showSource).toggleStyle(.button) }
            Spacer(minLength:0)
        }.onDisappear { pdf = nil; image = nil; text = nil; message = nil; rendered = nil; showSource = false }
        .task(id:entry.path) {
            let ext = (entry.path as NSString).pathExtension.lowercased()
            let preloaded = cachedData; let path = entry.path
            let worker = Task.detached(priority:.userInitiated) { () -> ArchiveEntryContent in
                let data = try preloaded ?? ArchiveReader.preview(url,path:entry.path)
                try Task<Never,Never>.checkCancellation()
                if ["png","jpg","jpeg","gif","webp","tif","tiff"].contains(ext), let source = CGImageSourceCreateWithData(data as CFData,nil) {
                    let image = CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:1800] as CFDictionary)
                    return ArchiveEntryContent(image:image)
                }
                if ext == "pdf" {
                    guard let document = PDFDocument(data:data), !document.isLocked, document.pageCount > 0 else { throw ArchiveReader.failure("The archived PDF is damaged, password protected or has no readable pages.") }
                    return ArchiveEntryContent(pdf:document)
                }
                guard let document = CodeDocument(data:data,path:path,strict:true) else { return ArchiveEntryContent() }
                let formatted = isMarkdown(URL(fileURLWithPath:path)) && !document.truncated ? try nativeMarkdown(document.text) : nil
                return ArchiveEntryContent(code:document,formatted:formatted)
            }
            do {
                let content = try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
                guard !Task.isCancelled else { return }
                if let cg = content.image { image = NSImage(cgImage:cg,size:.zero) }
                else if let document = content.pdf { pdf = document }
                else if let code = content.code { rendered = content.formatted; text = code }
                else { message = "No built-in preview for this entry." }
            } catch { if !Task.isCancelled { message = error.localizedDescription } }
        }
    }
}
