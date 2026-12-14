<div align="center">

<img src="assets/images/logo.png" alt="LocalLeaf Logo" width="110" height="110" />

# LocalLeaf

**A fast, offline-first Overleaf-style LaTeX IDE built with Flutter Desktop.**

[![Flutter](https://img.shields.io/badge/Flutter-3.50+-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.14+-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Build & Release Windows](https://github.com/ImPrajwalAcharya/localleaf/actions/workflows/release-windows.yml/badge.svg)](https://github.com/ImPrajwalAcharya/localleaf/actions/workflows/release-windows.yml)
[![Latest Release](https://img.shields.io/github/v/release/ImPrajwalAcharya/localleaf?color=2EB85C)](https://github.com/ImPrajwalAcharya/localleaf/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

[Features](#-features) •
[Installation](#-installation) •
[LaTeX Engines](#-latex-engines--zero-setup-tectonic) •
[Shortcuts](#%EF%B8%8F-keyboard-shortcuts) •
[Architecture](#-architecture) •
[Development](#-development--building) •
[License](#-license)

</div>

---

## Why LocalLeaf?

Writing papers, theses, and resumes in LaTeX shouldn't require paying for cloud compile time, fighting browser lag, or manually juggling terminal commands. **LocalLeaf** brings the modern split-pane Overleaf workflow directly to your desktop—100% local, private, fast, and backed by your own filesystem and Git history.

---

## ✨ Features

### 🖥️ Modern Split-Pane IDE
- **Resizable 3-pane workspace:** Project File Tree + Document Outline on the left, Syntax-Highlighted Editor in the center, and Live PDF Preview on the right.
- **Dark & Light themes** crafted for long writing sessions.
- **Clean project folders:** Auxiliary TeX files (`.aux`, `.log`, `.out`, `.fls`, `.synctex.gz`, `.bbl`) are isolated inside `.build/`, with a one-click **Clean `.build` Cache** button in the toolbar.

### ✍️ Smart LaTeX Editor
- **Syntax highlighting & line numbers** powered by `re_editor` + `re_highlight`.
- **Context-aware autocomplete** indexed live across all `.tex` and `.bib` files (including unsaved buffers):
  - `\cite{`, `\parencite{`, `\textcite{` → BibTeX keys with paper title & year
  - `\ref{`, `\eqref{`, `\autoref{` → `\label{}` targets with file & line number
  - `\begin{` / `\end{` → common LaTeX environments
  - `\` → common LaTeX commands and math snippets
- **Formatting toolbar:** One-click Bold, Italic, Section, Inline Math, Equation, Bullet List, Table, Figure, and Citation insertion (wraps selected text automatically).
- **Full Find & Replace:** `Ctrl+F` / `Ctrl+H` with Match Case (`Aa`), Regular Expressions (`.*`), Replace, and Replace All.
- **Document Outline & Live Word Count:** Clickable `\chapter` / `\section` / `\subsection` jump tree in the sidebar and real-time prose word count in the status bar.

### 📄 Live PDF Preview & SyncTeX
- **Native PDFium rendering (`pdfrx`)** with smooth desktop scrolling, zoom controls, page counter, **Export PDF As…**, and **Open in System Viewer**.
- **Zero Windows file-lock issues:** PDFs are loaded into memory so compilers can overwrite `.build/main.pdf` cleanly on every recompile while preserving your current page and zoom.
- **Pure-Dart Bidirectional SyncTeX** (no external `synctex` CLI required):
  - **PDF → Code:** Double-click anywhere on the PDF to jump straight to the source file and line.
  - **Code → PDF:** Press `Ctrl+J` (or click the crosshair icon) to scroll and highlight your cursor's exact location in the PDF.

### ⚙️ Pluggable Compilation, BibTeX & Biber
- Supports **`pdfLaTeX`**, **`XeLaTeX`**, **`latexmk`**, and **`Tectonic`**—switchable anytime from the toolbar.
- **Automatic multi-pass & bibliography resolution:** Detects `\bibdata{}` (classic BibTeX) and `.bcf` (`biblatex` + Biber), syncs `.bib`/`.bst` assets, and runs follow-up passes automatically.
- **Live compiler streaming & parsed diagnostics:** Watch real-time compiler output while building and click any error or warning in the **Problems** tab to jump directly to the offending line.
- **Debounced Auto-Compile** with in-flight build cancellation.

### 🕒 Local Git Version History & Asset Management
- **Overleaf-style History & Diff Viewer:** Inspect uncommitted changes and past snapshots in a color-coded unified diff viewer, save labeled milestones, or restore any snapshot without rewriting history.
- **Automatic Throttled Snapshots:** Automatically saves `[Auto]` checkpoints on successful builds (configurable cooldown: 1m / 2m / 5m / 10m) and auto-initializes Git with a LaTeX `.gitignore` on new projects.
- **Drag-and-drop everywhere:**
  - Drag images onto the **Editor** to upload into `images/` and insert `\includegraphics` at the cursor.
  - Drag images/files onto the **File Tree** to import, or click images for an instant preview dialog.
  - Drag files & folders **between folders or back to the project root** with automatic open-tab path remapping.
- **4 Built-in Templates:** Starter Article, IEEE Two-Column Paper (with `references.bib`), Modern Resume / CV, and Multi-File Thesis / Report.

---

## 📦 Installation

### Option 1 — Download Prebuilt Release (Recommended for Windows)
1. Go to the [**Releases**](https://github.com/ImPrajwalAcharya/localleaf/releases) page.
2. Download either:
   - **`LocalLeaf-Setup-<version>.exe`** — Windows installer (Start Menu & optional Desktop shortcut), or
   - **`LocalLeaf-<version>-Windows-x64-Portable.zip`** — unzip and run `localleaf.exe` directly.
3. *(Optional)* Verify the download integrity using the attached `SHA256SUMS.txt` file.

> **Code Signing:** Free code signing provided by [SignPath.io](https://signpath.io), certificate by [SignPath Foundation](https://signpath.org).  
> If you download an unsigned pre-release build and Windows SmartScreen shows a warning, click **More info → Run anyway** (or verify the SHA-256 checksum against the release page).

### Option 2 — Build from Source (Windows / macOS / Linux)
**Prerequisites:** [Flutter SDK](https://docs.flutter.dev/get-started/install) `3.50+` (Dart `3.14+`)

```bash
git clone https://github.com/ImPrajwalAcharya/localleaf.git
cd localleaf
flutter pub get
flutter run -d windows   # or -d macos / -d linux
```

---

## 🔧 LaTeX Engines & Zero-Setup Tectonic

LocalLeaf works with **any** local TeX distribution you already have installed—and even works on machines with **no LaTeX installed at all**:

| Engine | Best For | Notes |
| :--- | :--- | :--- |
| **pdfLaTeX** *(Default)* | Fast everyday LaTeX, IEEE, BibTeX & Biber | Auto-detected from MiKTeX / TeX Live |
| **XeLaTeX** | System OpenType/TrueType fonts, Unicode | Auto-detected from MiKTeX / TeX Live |
| **Tectonic** | Zero-setup offline writing (~25 MB) | **One-click Download & Install** built into Welcome screen & Settings |
| **latexmk** | Complex custom multi-pass builds | Requires Perl on Windows |

> **No LaTeX installed?** Launch LocalLeaf and click **Download & Install Tectonic** right from the Welcome screen (or Settings). Tectonic automatically fetches and caches only the LaTeX packages your document uses.

---

## ⌨️ Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `Ctrl + Enter` | Compile / Recompile document |
| `Ctrl + S` | Save active file (and compile if Auto-compile is on) |
| `Ctrl + J` | SyncTeX Forward Search (Editor → PDF) |
| `Double-click PDF` | SyncTeX Inverse Search (PDF → Editor) |
| `Ctrl + F` | Find in file |
| `Ctrl + H` | Find & Replace in file |
| `Ctrl + W` | Close active editor tab |

---

## 🏗 Architecture

```mermaid
flowchart LR
    UI["Split-Pane IDE\n(Files & Outline | Editor | PDF | Logs)"]
    Workspace["Workspace & Templates\n(CRUD, Drag-Drop, Tabs)"]
    Index["Project Index\n(\\label, .bib, Outline)"]
    Compiler["Pluggable Compiler\n(pdfLaTeX / XeLaTeX / Tectonic / BibTeX / Biber)"]
    SyncTeX["Pure-Dart SyncTeX\n(.synctex.gz Forward/Inverse)"]
    History["Local Git History\n(Auto Snapshots & Diffs)"]

    UI <--> Workspace
    Workspace --> Index
    Index --> UI
    Workspace --> Compiler
    Compiler -->|"In-memory PDF bytes + Live Log"| UI
    Compiler -->|".build/*.synctex.gz"| SyncTeX
    SyncTeX <--> UI
    Compiler -->|"On success (throttled)"| History
```

### Project Structure
```text
lib/
├── main.dart                     # App entrypoint & PDFium initialization
├── app.dart                      # Theme & MaterialApp configuration
├── core/
│   ├── models/                   # Project, Tab, CompileResult, Diagnostic, Settings models
│   └── theme/                    # Dark & light IDE themes
└── features/
    ├── ide/                      # Main split-pane IDE shell, toolbar, status bar, shortcuts
    ├── workspace/                # File tree, drag-and-drop move/import, templates, outline panel
    ├── editor/                   # re_editor LaTeX editor, autocomplete, formatting bar, outline/word count
    ├── compiler/                 # Engine detection, multi-pass/BibTeX/Biber runner, log parser, Tectonic installer
    ├── preview/                  # pdfrx in-memory PDF viewer, SyncTeX overlays, PDF export
    ├── synctex/                  # Pure-Dart .synctex.gz parser & forward/inverse search
    ├── logs/                     # Problems diagnostics list & live raw compiler log viewer
    ├── history/                  # Local Git snapshot timeline, unified diff viewer, restore
    └── settings/                 # Engine configuration, custom paths, auto-compile & snapshot settings
```

---

## 🛠 Development & Building

### Run Tests & Static Analysis
```bash
flutter analyze
flutter test
```

### Build Windows Release Locally
```bash
flutter build windows --release
```
The standalone executable and DLLs are output to `build/windows/x64/runner/Release/`.

### Automated Releases via GitHub Actions
Push a version tag to trigger [`.github/workflows/release-windows.yml`](.github/workflows/release-windows.yml), which automatically runs analysis, tests, builds the Windows Release, packages both the **Portable `.zip`** and **Inno Setup `.exe` installer**, and publishes a GitHub Release:

```bash
git tag v1.0.0
git push origin v1.0.0
```

---

## 🤝 Contributing

Contributions, bug reports, and feature suggestions are welcome!
1. Fork the repository
2. Create a feature branch (`git checkout -b feat/my-feature`)
3. Run `flutter analyze` and `flutter test`
4. Open a Pull Request

---

## 🔒 Privacy Policy

LocalLeaf is an **offline-first** desktop application. It **does not collect, store, or transmit** any personal data, analytics, crash reports, or telemetry. Your `.tex` files, PDFs, and Git history stay strictly on your local computer. Network requests are only made when you explicitly trigger the optional **Download & Install Tectonic** button (GitHub Releases API) or when Tectonic fetches LaTeX packages on demand.

---

## 📄 License

Distributed under the **MIT License**. See [LICENSE](LICENSE) for full details.

Copyright © 2026 **Prajwal Acharya**.
