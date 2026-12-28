import Foundation
import Darwin
@main struct ArchiveTests {
    static func main() async throws {
        let root = URL(fileURLWithPath:CommandLine.arguments[1]); var checks:[String:Bool] = [:]
        func check(_ name:String,_ value:Bool) { checks[name] = value; print("\(value ? "PASS" : "FAIL") \(name)") }
        for format in ["zip","tar","tar.gz","tar.bz2"] {
            let file = root.appendingPathComponent("valid."+format)
            let list = try ArchiveReader.list(file)
            check(format+"Hierarchy",list.items.contains{$0.path == "nested/你好.txt" && $0.size == 5} && list.items.contains{$0.path == "nested" && $0.directory})
            check(format+"Preview",try ArchiveReader.preview(file,path:"nested/你好.txt") == Data("hello".utf8))
        }
        for name in ["traversal.tar","linkpayload.tar","linkconflict.tar","linkbomb.zip","paxsize.tar","paxsparse.tar","globalpath.tar","fifo.tar","absolute.zip","duplicate.zip","deep.tar","huge.tar","corrupt.zip","truncated.zip","encrypted.zip","oversize.zip","many.tar","bomb.zip","valid.tar.xz","localmethod.zip","crc.zip","truncated.tar","truncated.tgz","metadata.tar","headerbomb.tgz","checksum.tar","conflict.tar"] {
            do { _ = try ArchiveReader.list(root.appendingPathComponent(name)); check(name+"Rejected",false) } catch { check(name+"Rejected",true) }
        }
        for method in ["copy","lzma1","lzma2","encoded"] {
            let url = root.appendingPathComponent(method+".7z")
            check(method+"7zListing", try ArchiveReader.list(url).items.contains { $0.path == "nested/你好.txt" && $0.size == 5 })
            check(method+"7zPreview", try ArchiveReader.preview(url,path:"nested/你好.txt") == Data("hello".utf8))
        }
        check("solid7z", try ArchiveReader.preview(root.appendingPathComponent("solid.7z"),path:"nested/你好.txt") == Data("hello".utf8))
        for codec in ["copy","lzma1","lzma2"] {
            check("official"+codec+"7z", try ArchiveReader.preview(root.appendingPathComponent("official-"+codec+".7z"),path:"nested/你好.txt") == Data("hello".utf8))
        }
        for name in ["official-encrypted","official-dictionary"] {
            do { _ = try ArchiveReader.list(root.appendingPathComponent(name+".7z")); check(name+"Rejected",false) } catch { check(name+"Rejected", name != "official-encrypted" || error.localizedDescription.contains("encrypted")) }
        }
        let sevenStart = ProcessInfo.processInfo.systemUptime
        check("large7zOutput",try ArchiveReader.preview(root.appendingPathComponent("large.7z"),path:"large.txt").count == 8*1024*1024)
        let sevenSeconds = ProcessInfo.processInfo.systemUptime-sevenStart
        let activeSeven = Task.detached { try ArchiveReader.list(root.appendingPathComponent("large.7z")) }
        try await Task.sleep(nanoseconds:1_000_000); let sevenCancelStart = ProcessInfo.processInfo.systemUptime; activeSeven.cancel()
        do { _ = try await activeSeven.value; check("active7zCancellation",false) } catch is CancellationError { check("active7zCancellation",true) }
        let sevenCancelSeconds = ProcessInfo.processInfo.systemUptime-sevenCancelStart
        check("empty7z", try ArchiveReader.list(root.appendingPathComponent("empty.7z")).items.isEmpty)
        for name in ["traversal","absolute","deep","backslash","dictionary","lzma1-dictionary","oversize","duplicate","reparse","conflict","startcrc","headercrc","datacrc","truncated","metadata","count","integer","encrypted","headerbomb","invalidutf16","bomb","largeentry","headerdictionary"] {
            do { _ = try ArchiveReader.list(root.appendingPathComponent(name+".7z")); check(name+"7zRejected",false) } catch { check(name+"7zRejected",true) }
        }
        let sevenWorker = Task.detached { withUnsafeCurrentTask { $0?.cancel() }; return try ArchiveReader.list(root.appendingPathComponent("solid.7z")) }
        do { _ = try await sevenWorker.value; check("7zCancellation",false) } catch is CancellationError { check("7zCancellation",true) }
        check("emptyZip",try ArchiveReader.list(root.appendingPathComponent("empty.zip")).items.isEmpty)
        let worker = Task.detached { withUnsafeCurrentTask{$0?.cancel()}; return try ArchiveReader.list(root.appendingPathComponent("valid.tar")) }
        do { _ = try await worker.value; check("cancellation",false) } catch is CancellationError { check("cancellation",true) }
        check("emptyTar", try ArchiveReader.list(root.appendingPathComponent("empty.tar")).items.isEmpty)
        let started = ProcessInfo.processInfo.systemUptime
        let large = try ArchiveReader.list(root.appendingPathComponent("large.tar"))
        let largeSeconds = ProcessInfo.processInfo.systemUptime-started
        check("largeTar",large.items.count == 5001)
        let zipStart = ProcessInfo.processInfo.systemUptime
        check("largeZipPreview",try ArchiveReader.preview(root.appendingPathComponent("large.zip"),path:"large.txt").count == 8*1024*1024)
        let zipSeconds = ProcessInfo.processInfo.systemUptime-zipStart
        let repeatedStart = ProcessInfo.processInfo.systemUptime
        for _ in 0..<20 { _ = try ArchiveReader.preview(root.appendingPathComponent("valid.zip"),path:"nested/你好.txt") }
        let repeatedSeconds = ProcessInfo.processInfo.systemUptime-repeatedStart
        let session = try ArchiveReader.openSession(root.appendingPathComponent("solid.7z"))
        check("archiveSessionCachesSolid7z", session.entries["nested/你好.txt"] == Data("hello".utf8))
        for (fileName, expectedContent, expectedEntry) in [("app.log.gz", "log line 1\n", "app.log"), ("dump.sql.bz2", "SELECT 1;\n", "dump.sql")] {
            let singleURL = root.appendingPathComponent(fileName)
            let singleListing = try ArchiveReader.list(singleURL)
            check(fileName+"SingleFileListing", singleListing.items.count == 1 && singleListing.items[0].path == expectedEntry)
            check(fileName+"SingleFilePreview", try ArchiveReader.preview(singleURL, path: expectedEntry) == Data(expectedContent.utf8))
        }
        // Links are listed for display only: no payload, no cached bytes and no preview.
        for (name, link, target) in [("links.tar","sym","../../etc/passwd"),("links.tar","hard","a.txt"),("links.zip","sym","../../etc/passwd"),("symlink.tar","link","target"),("hardlink.tar","link","target"),("mac.zip","mac/sym","a.txt"),("symlink.7z","nested/你好.txt","hello")] {
            let url = root.appendingPathComponent(name)
            let opened = try ArchiveReader.openSession(url)
            let item = opened.listing.items.first { $0.path == link }
            check(name+"-"+link+"Listed", item?.link == target && item?.directory == false && item?.size == 0 && opened.entries[link] == nil)
            do { _ = try ArchiveReader.preview(url, path:link); check(name+"-"+link+"NotOpened",false) } catch { check(name+"-"+link+"NotOpened",true) }
        }
        for name in ["longlink-gnu.tar","longlink-pax.tar"] {
            check(name+"Target", try ArchiveReader.list(root.appendingPathComponent(name)).items.first?.link == String(repeating:"t",count:300))
        }
        check("linkTargetHidesBidiControls", try ArchiveReader.list(root.appendingPathComponent("bidilink.tar")).items.first?.link == "a\u{fffd}gnp.exe")
        for (name, path) in [("links.tar","a.txt"),("links.zip","a.txt"),("git.tar.gz","p/a.txt"),("xattr.tar","a.txt"),("mac.tgz","mac/a.txt"),("mac.zip","mac/a.txt"),("inner.gz","nested/你好.txt")] {
            check(name+"-everydayPreview", try ArchiveReader.preview(root.appendingPathComponent(name),path:path) == Data("hello".utf8))
        }
        for name in ["big.log.gz","bigzeros.bin.gz"] {
            do { _ = try ArchiveReader.list(root.appendingPathComponent(name)); check(name+"SizeMessage",false) } catch { check(name+"SizeMessage",error.localizedDescription.contains("32 MiB")) }
        }
        let zeros = try ArchiveReader.openSession(root.appendingPathComponent("zeros.bin.gz"))
        check("zeroFilledFileIsNotAnEmptyTar", zeros.listing.items.map(\.path) == ["zeros.bin"] && zeros.entries["zeros.bin"]?.count == 4096)
        let shuffled = ["src/x","src-tauri/x","src.old","b10","src","a/B/c","b2","src-tauri","a/B","a/b","a","a/b/c"].map { ArchiveItem(path:$0,directory:false,size:0,modified:nil) }
        let ordered = ArchiveOrdering.tree(shuffled).map(\.path)
        func directlyFollows(_ child: String, _ parent: String) -> Bool { ordered.firstIndex(of:child) == ordered.firstIndex(of:parent).map { $0+1 } }
        check("treeKeepsChildrenUnderTheirFolder", directlyFollows("src/x","src") && directlyFollows("src-tauri/x","src-tauri") && directlyFollows("a/B/c","a/B") && directlyFollows("a/b/c","a/b") && ordered.first == "a")
        check("treeKeepsNaturalNumberOrder", ordered.firstIndex(of:"b2")! < ordered.firstIndex(of:"b10")!)
        let active = Task.detached { try ArchiveReader.list(root.appendingPathComponent("large.tar")) }
        try await Task.sleep(nanoseconds:1_000_000)
        let cancelStart = ProcessInfo.processInfo.systemUptime; active.cancel()
        do { _ = try await active.value; check("activeCancellation",false) } catch is CancellationError { check("activeCancellation",true) }
        let cancellationSeconds = ProcessInfo.processInfo.systemUptime-cancelStart
        var usage = rusage(); getrusage(RUSAGE_SELF,&usage)
        let metrics:[String:Any] = ["large7z8MiBSeconds":sevenSeconds,"sevenCancellationSeconds":sevenCancelSeconds,"largeZip8MiBSeconds":zipSeconds,"largeTar5000Seconds":largeSeconds,"twentyZipPreviewsSeconds":repeatedSeconds,"cancellationSeconds":cancellationSeconds,"peakRSSBytes":usage.ru_maxrss,"os":ProcessInfo.processInfo.operatingSystemVersionString,"processors":ProcessInfo.processInfo.processorCount]
        let report:[String:Any] = ["passed":checks.values.allSatisfy{$0},"checks":checks,"metrics":metrics]
        try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]).write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
        if !checks.values.allSatisfy({$0}) { exit(1) }
    }
}
