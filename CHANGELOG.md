# Changelog

## [1.2.0] - 2026-12-31

### Added
- Added the F-key file structure inspector to search elements by key, sort via headers, and preview image/text replacements inline or restore originals

### Changed
- Migrated the WPF shell and common web player controls onto shared MotionCore (`MotionShell`, `motion-layout.js`, `motion-ui.js`, `motion-interactions.js`), removing ~300 lines from `SvgaViewerPanel.xaml.cs` and unifying toolbar/menu/background interactions across the player family
- Replaced Windows icon font glyphs with inline SVG icons

### Documentation
- Updated bilingual READMEs, unified plugin navigation links, and improved mobile layout and in-panel scrolling for long guides

# Changelog

## [1.1.3] - 2026-12-29

### Changed
- Background button now matches the rest of the QuickLook player family: a short click cycles default → checker → white → black, while holding for ~450 ms (or right-clicking) opens the full color palette; releasing a long press does not trigger an extra cycle

## [1.1.2] - 2026-12-23

### Added
- Shared `perf-profiler.js` engine aligned with PagViewer: per-frame whole-clip timeline, `max(60, (width+1)/4)` column aggregation, stacked colors, `#E00F42` over-budget warning, hover readout, and AVG/MAX statistics
- New Render row (microseconds, measured around `SVGAPlayer._renderer.drawFrame`) and Frame Interval row (milliseconds), each with current, AVG, and MAX values

### Changed
- Performance chart now records `drawFrame` duration per animation frame instead of a 64-sample rolling FPS buffer; the fixed reference line and green/yellow/red history colors were removed
- Progress bar and status dot now turn `#E00F42` when the current draw time exceeds the frame budget (`2×` on the first frame, `1×` afterwards)
- Copy summary includes Render and Frame Interval average values
- Top-bar panels and popups are now mutually exclusive: pinning File Info & Performance automatically closes File Structure (and vice versa), and opening playback/debug options or the background color picker closes any pinned panel
- Hover preview for File Info & Performance is suppressed while File Structure is open, so the two overlays no longer stack on top of each other

## [1.1.1] - 2026-11-25

### Changed
- Unified monochrome spinning Loading indicator and localized initial loading text in `SvgaViewerPanel.xaml(.cs)`

## [1.1.0] - 2026-11-25

### Added
- Frame-by-frame stepping controls (`stepToFrame`, previous/next buttons, Left/Right arrow keys, Space to play/pause)
- Frame counter in playback bar (`currentFrame/totalFrames`)
- Unified bottom-right transparent Info & Performance panel via Info button or `L` key (duration, dimensions, file size, resource memory, sprites/images/audios count, real-time FPS & frame-time waveform with target budget line, bar hover readout, status dot, edge resize, double-click reset, and summary copy)
- Independent single-panel File Structure table via Structure button or `F` key (sortable headers, live key filter, semantic type badges, left-edge resize, tag footer, double-click inline `setImage` / `setText`, and `clearDynamicObjects` reset)
- Playback & Debug options menu (`#btnOpts`): frame range playback (`startAnimationWithRange`), reverse playback, `fillMode` (Forward/Backward), and `setContentMode` (AspectFit/AspectFill/Fill)
- Zoom percentage indicator (`#zoomInfo`) and `onFinished` non-loop playback state sync
- Native monochrome gray/white styling and full bilingual i18n across all menus and panels

### Fixed
- Merged duplicate `wheel` event listeners for Ctrl+Scroll zoom and volume control
- Fixed `setContentMode` canvas container sizing and control bar `z-index` layering

## [1.0.0] - 2026-08-25

### Added
- Initial release
- SVGA 1.x and 2.x format support
- SVGAPlayer-Web 2.3.1 + JSZip 3.1.4
- Play/Pause, Progress bar, Loop toggle
- Volume control (button, slider, mouse wheel)
- Background switcher (default/checkerboard/white/black/custom color)
- File info panel (dimensions, frames, FPS, sprites, version)
- Save as PNG, Copy file to clipboard
- Window drag, Auto-hide control bar
- QuickLook Dark/Light theme support
- Bilingual support (Chinese/English)
- Priority=10 to override official ImageViewer
- GitHub Actions CI/CD workflow
