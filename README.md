<div align="center">

# PeekKit

**A closer look, with Space.**

Browse folders, analyze disk usage, inspect archives, and read Markdown & large PDFs right inside Finder Quick Look.

[![Platform](https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-000000?logo=apple)](docs/INSTALL.md)
[![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2F%20AppKit-F05138?logo=swift&logoColor=white)](docs/BUILDING.md)
[![Release](https://img.shields.io/github/v/release/LujiaChen/PeekKit)](https://github.com/LujiaChen/PeekKit/releases/latest)
[![License](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

[简体中文](README.zh-CN.md) · [Latest Release](https://github.com/LujiaChen/PeekKit/releases/latest) · [Installation](docs/INSTALL.md) · [Changelog](CHANGELOG.md)

</div>

![PeekKit recursive folder analysis](docs/images/folder-analysis.jpg)

## Features

- **Folder Browsing in Quick Look** — Switch between Grid, List, and lazily expanded Tree views. Sort by name, date, size, or type, filter by file type or a copied name without rescanning disk, and toggle hidden files. Finder keeps key presses for itself while Quick Look is open, so everything works with the mouse; typing a filter and the shortcuts `⌘F`, `⌘[`, `⌘R` and `⇧⌘.` work in the PeekKit app.
- **Background Space Analysis** — Recursively measure logical size and allocated disk blocks without blocking the UI or triggering iCloud downloads. Inspect extension breakdowns, top 20 largest files and nested folders, and copy summaries as JSON or CSV.
- **Safe Archive Inspection** — Browse `ZIP`, `TAR`, `TGZ`, `TBZ2`, `7z` (Copy/LZMA1/LZMA2), and single-file `.gz` / `.bz2` archives without extracting to disk, with strict header preflighting and fail-closed limits against unsafe paths or decompression bombs.
- **Offline Markdown & Large PDFs** — Render Markdown with tables, syntax-highlighted code blocks, and checklists in light or dark appearance (plus Source toggle), and scroll large file-backed PDFs smoothly with zoom and a native page menu.
- **Code & Text Viewer** — Open source files inside folders and archives with syntax colours, line numbers, find by selecting text, line wrapping and copy, including types macOS does not recognise such as Rust, Go and `.env`.
- **Native & Zero Dependencies** — Built purely with Swift, SwiftUI, and AppKit as two sandboxed Quick Look extensions (`PeekKit Folder` and `PeekKit Markdown`) with no third-party Swift packages and no network entitlement.

## Screenshots

| 7z archive tree in Finder | Markdown preview |
| --- | --- |
| ![7z tree in Finder](docs/images/1.3.1/finder-7z-tree.png) | ![Markdown preview in PeekKit](docs/images/markdown-preview.jpg) |

## Installation

Requires **Apple Silicon** and **macOS 14 or later**.

### Pre-built App (Recommended)

1. Download `PeekKit-<version>-arm64-adhoc.dmg` (or `.zip`) and `SHA256SUMS.txt` from the [Latest Release](https://github.com/LujiaChen/PeekKit/releases/latest).
2. Verify the checksum, copy **PeekKit.app** to `/Applications`, and run the installation helper from the mounted DMG or extracted folder:

```sh
bash ./install-app.sh --allow-quarantine-removal
```

3. Open **PeekKit** once, then enable **PeekKit Folder** and **PeekKit Markdown** in **System Settings → General → Login Items & Extensions → Quick Look**.
4. Select any folder, archive, or Markdown file in Finder and press **Space**.

> **Note:** Pre-built releases are ad-hoc signed rather than Apple notarized. See [docs/INSTALL.md](docs/INSTALL.md) for checksum verification and troubleshooting.

### Build from Source

Requires Xcode (no Apple Developer account or external package downloads needed):

```sh
git clone https://github.com/LujiaChen/PeekKit.git
cd PeekKit
./build.sh
```

Move `.build/PeekKit.app` to `/Applications` (or run `./install.sh` instead of `./build.sh` to build, replace `/Applications/PeekKit.app`, and refresh Quick Look automatically).

## Documentation

- [Changelog](CHANGELOG.md) — Release history (v1.1.0 – v1.5.1)
- [Disk Analysis Definitions & Limits](docs/ANALYSIS.md) — Logical vs. allocated size, symlinks, hard links, and cloud placeholders
- [Archive Security Limits](docs/ARCHIVES.md) — Supported codecs, memory budgets, and fail-closed rules
- [PDF Architecture](docs/PDF.md) — Descriptor-pinned file-backed viewing
- [Building & Architecture](docs/BUILDING.md) · [Testing & Validation](docs/TESTING.md)

## License & Acknowledgments

Released under the [MIT License](LICENSE). Bundles Marked and DOMPurify (see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)). Folder analysis was inspired by [PeekX](https://github.com/altic-dev/PeekX) and independently implemented.
