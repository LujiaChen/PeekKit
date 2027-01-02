# Changelog

## 1.5.1 — Filter without typing in Quick Look (build 12)

- Filter folders and archives in Quick Look without typing: choose a file type from a menu, or paste a copied name. Finder keeps key presses for itself while Quick Look is open, so the old text fields could not be used there. The PeekKit app keeps them.
- Label the Paste button in the code viewer, so it is no longer easy to confuse with Copy.
- Stop showing keyboard shortcuts in Quick Look that only work in the PeekKit app.

## 1.5.0 — Code viewer & archive compatibility (build 11)

- Add a code and text viewer for files opened inside folders and archives: syntax colours for 27 languages and formats, line numbers, find, optional line wrapping and copy. Finder keeps key presses for itself, so in Quick Look you find text by selecting it or pasting it with a button. The first 128 KB of a file is shown.
- Preview source files that macOS does not identify as text (Rust, Go, Kotlin, Lua, `.conf`, `.env`) and extensionless text such as `README` and `Makefile`. Binary files are detected and not shown as text.
- Read GB18030 / GBK Chinese text in folder and archive previews.
- Add `install.sh` to build and install from source in one step. It replaces only PeekKit and keeps the old app until the new one is verified.
- Use the same highlighter for Markdown code blocks in folder and archive previews.
- Open archives containing symbolic or hard links, macOS extended attributes or a `git archive` global header instead of rejecting the whole file. Links are listed with their target but never resolved, previewed or opened.
- Keep archive tree children under their own folder when sibling names share a prefix (`src`, `src-tauri`).
- Make Retry reload an archive after a read failure, not only after cancelling.
- Report the 32 MiB limit for large single-file `.gz` / `.bz2` content, and stop showing zero-filled files as empty archives.
- Preserve code blocks, tables, quotes and paragraphs inside Markdown list items in folder and archive previews.

## 1.4.0 — Performance, archive & UI bug fixes (build 10)

- Render folder Markdown previews off the main thread using cached per-bundle `JSContext` and `marked.lexer` tokens, avoiding `NSAttributedString(html:)` main-thread stalls and Swift 6 `Sendable` warnings.
- Cache decoded archive sessions (`ArchiveSession`) to avoid redundant full-archive decompression when browsing entries, eliminate unnecessary `subdata` copies during 7z CRC checks, and add single-file `.gz` / `.bz2` preview fallback.
- Preserve scroll position when returning from file or archive entry previews, keep Tree mode preference intact when opening archive folders, display `Modified` timestamps in archive list rows when sorted by Modified, suppress duplicate archive headers in embedded previews, auto-reset the analysis copy indicator, and make analysis bar widths responsive.
- Fix `PDFPageMenu` pagination granularity for large PDFs and respond to memory pressure in `ThumbnailStore`.

## 1.3.3 — Pre-built downloads and installation (build 9)

- Add tag-triggered, regression-gated ARM ZIP/DMG/source packaging and SHA-256 manifests; manual/PR runs do not publish. Preserve existing release metadata and refuse asset overwrites.
- Add a credential-free installation helper: validate first, scoped opt-in quarantine removal, optional inside-out ad-hoc signing with entitlements preserved, extension registration and Quick Look cache refresh.
- Add isolated distribution regressions and English/Chinese installation guidance; clearly distinguish ad-hoc signing from Developer ID/notarization.

## 1.3.2 — Markdown & PDF stability (build 8)

- Restore folder Markdown viewport sizing, continuous table borders, complete CJK dates and predictable column wrapping. Preserve Preview/Source switching.
- Keep native Markdown body text readable in light and dark appearances without freezing a process-global CSS color; preserve syntax/link colors.
- Replace Finder's unusable PDF page text input with a bounded lazy native page menu. Preserve continuous file-backed PDF scrolling and zoom.
- Release the pinned PDF descriptor when cancellation arrives before the native view loads. Add repeated teardown and redundant-update regressions.
- Profile the original image-heavy PDF: three finite Finder sessions recovered to about 52–55 MB physical footprint, with idle CPU near zero. Native image decoding and page-triggered text recognition were observed; the reported 5.39 GB event was not reproduced. No hard PDFKit resource cap or speedup is claimed. [Validation](docs/VALIDATION-1.3.2.md).

## 1.3.1 — Large PDFs & safe 7z browsing (build 7)

- File-backed, descriptor-pinned PDFKit previews replace the 50 MB Data gate. Continuous scroll, zoom, page count and Go/Previous/Next controls; explicit PDF errors and cleanup.
- Independent bounded 7z header parser and raw system-liblzma bridge: Copy/LZMA1/LZMA2, solid substreams and compressed headers, 8 MiB dictionary cap, 16 MiB decoder-memory estimate budget.
- Register concrete 7z type; add official synthetic 7-Zip and malicious fixtures, PDF viewer/resource tests and CI coverage.
- Preserve ZIP/TAR and existing regression suites. Source-only stable release, ad-hoc signing, no new network permission/service.


## 1.3.0 — Archive Browsing & File Inspector

- Fix concrete TGZ/TBZ2 Quick Look type registration; final Finder checks cover supported archives and filename aliases.

- Add an asynchronous metadata-only file information panel for existing file previews.
- Archive tree/directory browsing, search, sorting and bounded in-memory previews for ZIP/TAR/GZip/BZip2 TAR. Unsafe entries fail closed.
- Persisted Type/Modified/Size list-column toggles; bounded local image/PDF inspector metadata.
- Bounded raw filter expansion, fixed-header TAR preflight and ZIP local/central consistency checks; malicious metadata and compressed-header bomb regressions.
- Native safe Markdown previews for selected entries; cancellation controls and expanded cached list columns.
- Authentic standalone snapshots and scoped memory/timing measurements; Finder/VoiceOver limits disclosed.

## 1.2.0 — browsing, analysis and offline rendering

- Lazy, bounded tree view; typed list column, type sorting, contextual open/reveal/copy actions and keyboard navigation.
- Cached visible rows computed on a worker; searching does not restart filesystem scans.
- Recursive top folders alongside top files; overlapping totals and incomplete folders labeled; JSON/CSV clipboard summaries include scope and omissions.
- Shared escaped-HTML Markdown body, bounded lexical highlighting and HTML table of contents, with source-view keyboard support.
- Local residency checks shared by browser and previews; background PDF/image/text/Markdown work and generation-aware WebKit completions.
- Fixed stale thumbnail keys, UTF-8 truncation boundaries, cancellation-triggered error loads and synchronous preview I/O, exported per-file counts and folder-ranking empty-state labels.
- Browser, export, security and arithmetic regressions; CI builds both extensions and runs all test suites.
- Optional Developer ID/hardened-runtime signing and guarded notarization packaging. Default development builds remain unnotarized.

## 1.1.0 — initial public preview

- Recursive logical/allocated size analysis with incremental progress, Stop and Rescan.
- Extension distribution with counts/capacity and top-20 files under either size metric.
- Explicit scope, permission failures, cloud omissions and bounded partial results.
- Existing folder browsing and offline Markdown preview retained.
- Scanner/model regression tests and source-build documentation included.

Earlier local versions combined folder and Markdown previews and fixed empty-folder sizing and footer spacing. This is the first release prepared for public review; cross-machine installation remains unverified.
