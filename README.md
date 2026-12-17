# QuickLook.Plugin.SvgaViewer

<p align="center">
  <img src="docs/assets/svga-logo.png" width="96" height="96" alt="SvgaViewer logo">
</p>

<p align="center">
  <a href="https://github.com/yancongya/QuickLook.Plugin.SvgaViewer/releases"><img src="https://img.shields.io/github/v/release/yancongya/QuickLook.Plugin.SvgaViewer?label=release" alt="Release"></a>
  <a href="https://github.com/yancongya/QuickLook.Plugin.SvgaViewer/actions/workflows/build.yml"><img src="https://github.com/yancongya/QuickLook.Plugin.SvgaViewer/actions/workflows/build.yml/badge.svg?branch=master" alt="Build"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/yancongya/QuickLook.Plugin.SvgaViewer?label=license" alt="License"></a>
  <img src="https://img.shields.io/badge/QuickLook-4.x-4a6fa5" alt="QuickLook 4.x">
  <img src="https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-0078d4" alt="Windows 10 | 11">
  <img src="https://img.shields.io/badge/WebView2-SVGAPlayer-7739d8" alt="WebView2 · SVGAPlayer">
</p>

<p align="center"><a href="README.md">English</a> | <a href="README.zh-CN.md">简体中文</a></p>

A [QuickLook](https://github.com/QL-Win/QuickLook) plugin for previewing **SVGA** animation files in a WebView2 panel. It supports both **SVGA 1.x (ZIP)** and **2.x (zlib)** and adds playback controls, a structure inspector, performance telemetry, and PNG export on top of SVGAPlayer-Web. Landing page: https://yancongya.github.io/QuickLook.Plugin.SvgaViewer/

## Related repositories

| Repository | Description |
| --- | --- |
| [quicklook-workspace](https://github.com/yancongya/quicklook-workspace) | Workspace (meta) repository for the QuickLook plugin family: shared scripts and manifest |
| [quicklook-plugin-ship](https://github.com/yancongya/quicklook-plugin-ship) | Development and release guidelines (Agent Skill) for the plugin family |
| [QuickLook.Plugin.PagViewer](https://github.com/yancongya/QuickLook.Plugin.PagViewer) | PAG animation preview plugin |
| [QuickLook.Plugin.AlphaVideoViewer](https://github.com/yancongya/QuickLook.Plugin.AlphaVideoViewer) | Alpha-channel transparent video preview plugin |
| [QuickLook.Plugin.PluginManager](https://github.com/yancongya/QuickLook.Plugin.PluginManager) | Plugin manager for QuickLook's data folder |
| [QuickLook](https://github.com/QL-Win/QuickLook) | QuickLook host application |

## Features

- **SVGA 1.x + 2.x**: ZIP (`PK`) detection for 1.x and zlib detection for 2.x, rendered with SVGAPlayer-Web 2.3.1 and JSZip 3.1.4; Priority 10 overrides the built-in ImageViewer for `.svga` files
- **Playback controls**: auto-loop, play/pause, frame stepping, timeline seek, volume/mute, range playback, reverse playback, fill mode, and content mode
- **Info & Performance panel** (`L`): duration, dimensions, file size, resource memory, sprites/images/audio counts, live FPS, and a frame-time waveform with target budget line; draggable, edge-resizable, double-click reset, copy summary
- **File Structure inspector** (`F`): sortable columns, live key filter, semantic type badges, inline `setImage` / `setText` replacement preview, and `clearDynamicObjects` reset
- **Canvas & backgrounds**: zoom percentage indicator, Ctrl+wheel zoom, drag to pan, double-click reset, checkerboard/white/black/custom background, and window drag
- **Export & clipboard**: save the current frame as PNG beside the SVGA file; copy the original SVGA file with `Ctrl+C`
- **Native WPF shell**: monochrome loading indicator, QuickLook dark/light theme support, and Chinese/English UI

## Preview

These images come from the landing page `docs/assets/` set. The demo video is a real screen recording; the illustrations below are **functional diagrams, not Windows screenshots**.

https://github.com/user-attachments/assets/33abdb37-363e-4ca6-8084-8e5a4bb67f9e

| Press Space to preview | Playback & timeline |
| --- | --- |
| ![Press Space to preview](docs/assets/illustrations/01-space-preview.svg) | ![Playback & timeline](docs/assets/illustrations/02-timeline.svg) |
| **Transparency & zoom** | **Save the current frame** |
| ![Transparency & zoom](docs/assets/illustrations/03-transparency.svg) | ![Save the current frame](docs/assets/illustrations/05-export.svg) |

## Installation

1. Download `QuickLook.Plugin.SvgaViewer.qlplugin` from [Releases](https://github.com/yancongya/QuickLook.Plugin.SvgaViewer/releases)
2. Make sure QuickLook is running
3. Select the downloaded `.qlplugin` file and press Space to preview it
4. Click "Click here to install this plugin" to hand it to the official installer
5. Restart QuickLook

## Usage

1. Select a `.svga` file in File Explorer
2. Press Space; SvgaViewer opens when the file has a valid SVGA 1.x or 2.x header
3. Play, inspect, or export from the preview panel

| Action | How |
| --- | --- |
| Play / Pause | `Space` or the play button |
| Step one frame | `←` / `→` or the previous/next frame buttons |
| Seek | Click or drag the progress bar |
| Info & Performance panel | `L` or the Info button |
| File Structure inspector | `F` or the Structure button |
| Playback & Debug options | The Options button in the control bar |
| Zoom | `Ctrl` + mouse wheel |
| Pan / reset view | Drag the canvas / double-click the canvas |
| Save current frame | The Save PNG button (written beside the SVGA file) |
| Copy original file | `Ctrl+C` |
| Background picker | Right-click the background button |
| Volume / mute | Volume slider, mouse wheel, or mute button |

## Notes and caveats

- **Routing boundary**: only `.svga` files with an SVGA 1.x ZIP header (`PK\x03\x04`) or a recognized 2.x zlib header are handled; directories and other file types are ignored
- **Upstream QuickLook status**: the SVGA 1.x fix ([PR #1994](https://github.com/QL-Win/QuickLook/pull/1994)) was merged on 2026-09-01 and shipped in QuickLook **4.6.0** (released 2026-11-30). On 4.6.0+ the built-in viewer also reads SVGA 1.x; this plugin remains useful for older hosts (4.5.0 and earlier) and for its enhanced frame stepping, structure inspector, performance panel, and PNG export
- **Runtime dependency**: the embedded player requires the WebView2 Runtime; rendering performance depends on the local GPU and WebView2 build
- **PNG export**: the current frame is saved next to the source SVGA file, so that directory must be writable
- **Runtime replacements**: `setImage` / `setText` and `clearDynamicObjects` in the Structure inspector change the live preview only and are not written back to the SVGA file
- **System language**: the interface follows the system language (Chinese/English)

## Requirements

- Windows 10/11
- [QuickLook](https://github.com/QL-Win/QuickLook) 4.x
- [WebView2 Runtime](https://developer.microsoft.com/en-us/microsoft-edge/webview2/) (usually pre-installed on Windows 10/11)

## Build from source

```powershell
git clone https://github.com/yancongya/QuickLook.Plugin.SvgaViewer.git
cd QuickLook.Plugin.SvgaViewer
dotnet build -c Release
powershell -ExecutionPolicy Bypass -File Scripts/build.ps1
```

The package is `QuickLook.Plugin.SvgaViewer.qlplugin`. `Samples/` contains SVGA sample files for manual preview checks.

## Project structure

```
├── Plugin.cs                       # IViewer entry (Priority 10; .svga + 1.x/2.x header)
├── SvgaViewerPanel.xaml(.cs)       # WebView2 player panel
├── Resources/Web/                  # JSZip, SVGAPlayer-Web, and player.html UI
├── Samples/                        # Sample SVGA files for manual testing
├── Translations.config             # Chinese/English translations
├── Scripts/                        # build.ps1 / update-version.ps1
└── docs/                           # Landing page and docs/assets
```

## Feedback

Please open an [issue](https://github.com/yancongya/QuickLook.Plugin.SvgaViewer/issues) — Chinese or English is welcome.

## Changelog

See [CHANGELOG.md](CHANGELOG.md)

## Credits & License

- [QuickLook](https://github.com/QL-Win/QuickLook) by QL-Win
- [SVGAPlayer-Web](https://github.com/yyued/SVGAPlayer-Web) by YYED (yyued)
- [JSZip](https://github.com/Stuk/jszip) by Stuart Knightley
- UI design references official QuickLook plugins (VideoViewer, ImageViewer)
- License: [GPL-3.0](LICENSE)