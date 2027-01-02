<div align="center">

# PeekKit

**选中，按空格，预览。**

在 Finder 快速查看（Quick Look）中直接浏览文件夹、分析磁盘占用、透视压缩包并阅读 Markdown 与大体积 PDF。

[![Platform](https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-000000?logo=apple)](docs/INSTALL.md)
[![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2F%20AppKit-F05138?logo=swift&logoColor=white)](docs/BUILDING.md)
[![Release](https://img.shields.io/github/v/release/LujiaChen/PeekKit)](https://github.com/LujiaChen/PeekKit/releases/latest)
[![License](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

[English](README.md) · [最新版本下载](https://github.com/LujiaChen/PeekKit/releases/latest) · [安装说明](docs/INSTALL.md) · [更新日志](CHANGELOG.md)

</div>

![PeekKit 文件夹分析](docs/images/folder-analysis.jpg)

## 核心功能

- **Quick Look 文件夹浏览** — 支持网格、列表和按需展开的树形视图；按名称、日期、大小或类型排序，可按文件类型或已复制的名称即时筛选而不重扫磁盘，并可显示隐藏文件。Quick Look 打开时按键由 Finder 接收，因此所有操作都可用鼠标完成；输入文字筛选以及快捷键 `⌘F`、`⌘[`、`⌘R`、`⇧⌘.` 仅在 PeekKit 应用内有效。
- **后台磁盘空间分析** — 后台递归统计逻辑大小与实际占用磁盘块，不卡顿界面，也不触发 iCloud 云文件下载；支持扩展名分布、Top 20 大文件与子目录排名，以及 JSON / CSV 一键复制导出。
- **安全压缩包透视** — 无需解压到磁盘即可浏览与预览 `ZIP`、`TAR`、`TGZ`、`TBZ2`、`7z`（Copy / LZMA1 / LZMA2）及单文件 `.gz` / `.bz2`，具备严格的头部预检与路径穿越、解压炸弹防护。
- **代码与文本查看器** — 在文件夹和压缩包内直接查看源代码，支持语法高亮、行号、选中文字即可查找、自动换行与复制，并支持 GB18030 / GBK 中文文本。
- **离线 Markdown 与大文件 PDF** — 本地离线渲染 Markdown（表格、代码高亮、任务列表、亮暗外观适配与源码切换）；基于文件描述符的 PDF 阅读器支持流畅滚动、缩放与原生页码跳转菜单。
- **原生零依赖** — 纯 Swift / SwiftUI / AppKit 构建，日常使用无需主程序常驻；两项 Quick Look 扩展均无网络权限。

## 界面预览

| Finder 中的 7z 目录树 | Markdown 预览 |
| --- | --- |
| ![Finder 中的 7z 目录树](docs/images/1.3.1/finder-7z-tree.png) | ![Markdown 预览](docs/images/markdown-preview.jpg) |

## 安装

要求 **Apple Silicon** 及 **macOS 14 或更新版本**。

### 预编译安装包（推荐）

1. 前往 [Latest Release](https://github.com/LujiaChen/PeekKit/releases/latest) 下载 `PeekKit-<版本>-arm64-adhoc.dmg`（或 `.zip`）与 `SHA256SUMS.txt`。
2. 校验文件后将 **PeekKit.app** 拖入 `/Applications`，在挂载磁盘或解压目录中打开终端运行：

```sh
bash ./install-app.sh --allow-quarantine-removal
```

3. 打开 **PeekKit** 一次，在 **系统设置 → 通用 → 登录项与扩展 → 快速查看** 中启用 **PeekKit Folder** 与 **PeekKit Markdown**。
4. 在 Finder 中选中任意文件夹、压缩包或 Markdown 文件，按 **空格键** 即可预览。

> **说明：** 预编译版本使用临时签名（ad-hoc），未经 Apple 公证。完整校验与排障步骤见 [docs/INSTALL.md](docs/INSTALL.md)。

### 从源码构建

需要完整 Xcode（无需付费开发者账号或下载第三方包依赖）：

```sh
git clone https://github.com/LujiaChen/PeekKit.git
cd PeekKit
./build.sh
```

将 `.build/PeekKit.app` 放入 `/Applications`（或用 `./install.sh` 代替 `./build.sh`，一键完成编译、覆盖安装与 Quick Look 缓存刷新）。

## 延伸文档

- [更新日志](CHANGELOG.md) — 完整版本变更记录（v1.1.0 – v1.5.1）
- [统计范围与限制](docs/ANALYSIS.md) — 逻辑大小与磁盘占用、符号链接、硬链接及云文件占位说明
- [压缩包支持与安全边界](docs/ARCHIVES.md) — 支持编码、内存预算与安全校验规则
- [PDF 架构说明](docs/PDF.md) — 文件描述符钉住与资源回收机制
- [架构与构建](docs/BUILDING.md) · [测试与验证](docs/TESTING.md)

## 许可证与致谢

本项目基于 [MIT License](LICENSE) 开源。内置 Marked 与 DOMPurify（见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)）。文件夹空间分析功能以 [PeekX](https://github.com/altic-dev/PeekX) 为参考并独立实现。
