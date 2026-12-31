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

用于预览 **SVGA** 动画文件的 [QuickLook](https://github.com/QL-Win/QuickLook) 插件，面板基于 WebView2，完整支持 **SVGA 1.x（ZIP）** 与 **2.x（zlib）**，并在 [SVGAPlayer-Web](https://github.com/yyued/SVGAPlayer-Web) 之上提供播放控制、结构检查、性能面板与 PNG 导出。在线介绍页：https://yancongya.github.io/QuickLook.Plugin.SvgaViewer/

## 相关仓库

| 仓库 | 说明 |
| --- | --- |
| [quicklook-plugin-ship](https://github.com/yancongya/quicklook-plugin-ship) | 插件族开发与发布规范（Agent Skill）：打包、Release 说明、CI、宿主冒烟测试 |
| [QuickLook.Plugin.PagViewer](https://github.com/yancongya/QuickLook.Plugin.PagViewer) | PAG 动画预览插件 |
| [QuickLook.Plugin.AlphaVideoViewer](https://github.com/yancongya/QuickLook.Plugin.AlphaVideoViewer) | Alpha 透明视频预览插件 |
| [QuickLook.Plugin.GalaceanEffectsViewer](https://github.com/yancongya/QuickLook.Plugin.GalaceanEffectsViewer) | Galacean Effects 场景预览插件 |
| [QuickLook.Plugin.MotionViewer](https://github.com/yancongya/QuickLook.Plugin.MotionViewer) | PAG / SVGA / Alpha Video / Galacean Effects 四格式聚合预览插件 |
| [QuickLook.Plugin.PluginManager](https://github.com/yancongya/QuickLook.Plugin.PluginManager) | QuickLook 数据目录插件管理器 |
| [QuickLook](https://github.com/QL-Win/QuickLook) | QuickLook 官方宿主 |

> 开发与发版请配合全局 [quicklook-plugin-ship](https://github.com/yancongya/quicklook-plugin-ship) Agent Skill 使用：通过 `skilldo install --url https://github.com/yancongya/quicklook-plugin-ship` 安装，本地开发可用 `skilldo track-local` 指向本地仓库；本仓库不内嵌 Skill 副本。

## 功能特性

- **SVGA 1.x + 2.x**：1.x 通过 ZIP（`PK`）头识别，2.x 通过 zlib 头识别；使用 SVGAPlayer-Web 2.3.1 与 JSZip 3.1.4 渲染；Priority 10 覆盖官方 ImageViewer 对 `.svga` 的接管
- **播放控制**：自动循环、播放/暂停、逐帧步进、进度条跳转、音量/静音、区间播放、倒放、填充模式与内容模式
- **信息与性能面板**（`L`）：时长、尺寸、文件大小、资源内存、精灵/图片/音频数量、实时 FPS 与带目标预算线的帧耗时波形；支持拖拽、边缘缩放、双击复位与复制摘要
- **文件结构检查器**（`F`）：可排序表头、实时 key 过滤、语义类型徽章、`setImage` / `setText` 行内替换预览与 `clearDynamicObjects` 复位
- **画布与背景**：缩放百分比指示、`Ctrl` + 滚轮缩放、拖拽平移、双击复位、棋盘格/白色/黑色/自定义背景、点击背景拖动窗口
- **导出与剪贴板**：将当前帧保存为 PNG 到 SVGA 文件旁；按 `Ctrl+C` 复制原始 SVGA 文件
- **原生 WPF 外壳**：单色旋转 Loading 指示器、适配 QuickLook 明暗主题、中英双语界面

## 界面预览

以下实拍截图由 `Scripts/capture-screenshots.ps1` 驱动真实 WPF/WebView2 面板自动生成（1000×700 逻辑视口、2× 输出，`rose.svga`）。演示视频为实机录制。

https://github.com/user-attachments/assets/33abdb37-363e-4ca6-8084-8e5a4bb67f9e

| 播放与时间轴 | 文件信息与性能 | 文件结构 |
| --- | --- | --- |
| ![播放与时间轴](docs/assets/real-playback.zh.png) | ![文件信息与性能](docs/assets/real-info.zh.png) | ![文件结构](docs/assets/real-structure.zh.png) |

## 安装

1. 从 [Releases](https://github.com/yancongya/QuickLook.Plugin.SvgaViewer/releases) 下载 `QuickLook.Plugin.SvgaViewer.qlplugin`
2. 确保 QuickLook 正在运行
3. 选中下载的 `.qlplugin` 文件，按空格键预览
4. 点击「安装 / Click here to install this plugin」交给官方安装器
5. 重启 QuickLook

## 使用方法

1. 在资源管理器中选中 `.svga` 文件
2. 按空格键；文件带有有效的 SVGA 1.x 或 2.x 文件头时，SvgaViewer 会打开预览面板
3. 在面板中播放、检查结构或导出当前帧

| 操作 | 方式 |
| --- | --- |
| 播放 / 暂停 | `Space` 或播放按钮 |
| 逐帧步进 | `←` / `→` 或上一帧/下一帧按钮 |
| 跳转 | 点击/拖拽进度条 |
| 信息与性能面板 | `L` 或信息按钮 |
| 文件结构检查器 | `F` 或结构按钮 |
| 播放与调试选项 | 控制栏的选项按钮 |
| 缩放 | `Ctrl` + 鼠标滚轮 |
| 平移 / 复位画布 | 拖拽画布 / 双击画布 |
| 保存当前帧 | 保存 PNG 按钮（写到 SVGA 文件旁） |
| 复制原文件 | `Ctrl+C` |
| 背景选择 | 点击背景按钮循环切换（默认/棋盘格/白/黑）；长按约 450ms 或右键打开色板 |
| 音量 / 静音 | 音量滑块、鼠标滚轮或静音按钮 |

## 注意事项

- **路由边界**：只处理带有 SVGA 1.x ZIP 文件头（`PK\x03\x04`）或可识别 2.x zlib 文件头的 `.svga` 文件；目录和其他文件类型不接管
- **官方 QuickLook 现状**：SVGA 1.x 修复（[PR #1994](https://github.com/QL-Win/QuickLook/pull/1994)）已于 2026-09-01 合并，并随 QuickLook **4.6.0**（2026-11-30 发布）正式发布。4.6.0 及之后的官方 ImageViewer 也能读取 SVGA 1.x；本插件仍适用于旧版宿主（4.5.0 及更早），以及需要逐帧步进、结构检查器、性能面板与 PNG 导出的场景
- **运行依赖**：内嵌播放器依赖 WebView2 Runtime；实际渲染性能取决于本机 GPU 和 WebView2 版本
- **PNG 导出**：当前帧保存在源 SVGA 文件旁边，因此该目录需要可写
- **运行时替换**：结构检查器中的 `setImage` / `setText` 和 `clearDynamicObjects` 只修改当前预览，不会写回 SVGA 文件
- **界面语言**：跟随系统语言自动切换中文/英文

## 系统要求

- Windows 10/11
- [QuickLook](https://github.com/QL-Win/QuickLook) 4.x
- [WebView2 Runtime](https://developer.microsoft.com/zh-cn/microsoft-edge/webview2/)（Windows 10/11 通常已预装）

## 从源码构建

```powershell
git clone https://github.com/yancongya/QuickLook.Plugin.SvgaViewer.git
cd QuickLook.Plugin.SvgaViewer
dotnet build -c Release
powershell -ExecutionPolicy Bypass -File Scripts/build.ps1
```

产出 `QuickLook.Plugin.SvgaViewer.qlplugin`。`Samples/` 中提供 SVGA 示例文件，可用于手动预览检查。

## 项目结构

```
├── MotionCore/                     # 共享核心同步快照（manifest.json 校验，请勿手改）
├── MotionModule.targets            # 独立版与聚合版共用的模块编译声明
├── Plugin.cs                       # SVGA 格式模块（.svga + 1.x/2.x 文件头）与独立版入口（Priority 10）
├── SvgaViewerPanel.xaml(.cs)       # SVGAPlayer 播放适配面板
├── Resources/Web/                  # JSZip、SVGAPlayer-Web 与 player.html 格式适配界面
├── Samples/                        # 手动测试用 SVGA 示例文件
├── Translations.config             # 中英文翻译
├── Scripts/                        # build.ps1 / update-version.ps1
└── docs/                           # 落地页与 docs/assets 资源
```

### 共用核心与维护方式

本仓库只维护 SVGA 格式业务：`Plugin.cs` 中的 `Format` 负责 `.svga` 扩展名、SVGA 1.x ZIP / 2.x zlib 文件头识别和独立版入口（Priority 10），`SvgaViewerPanel` 与 `Resources/Web` 负责 SVGAPlayer 播放适配、格式专属界面与运行库。

公共 WPF 外壳、WebView2 生命周期、消息桥接、导出、界面语言、公共播放控件、背景交互、性能采样和通用 Web 布局/交互统一维护在 `quicklook-plugin-ship` Skill 的共享核心（`core/Shared`），并通过 `sync-motion-core.py` 同步为本仓库的 `MotionCore/` 快照（带 `manifest.json` 哈希校验）。请不要手改 `MotionCore/`；公共改动应回到共享核心完成并同步，再分别验证和构建独立版与聚合版。

同系列的 [QuickLook.Plugin.MotionViewer](https://github.com/yancongya/QuickLook.Plugin.MotionViewer) 是四格式聚合预览插件（Priority 101，带格式接管菜单），复用同一套共享核心与四个格式模块。在总工作区中，`scripts/build-motion.ps1` 会先自动同步核心快照，再通过 `sync-motion-modules.py` 把共享核心与四个格式模块同步到 `QuickLook.Plugin.MotionViewer/` 的聚合快照后构建总预览插件；因此共享核心修复和本仓库的格式业务更新会在总预览插件下一次构建时自动进入聚合版。独立插件保留自己的 Priority 和安装包，分别发布。

## 反馈

有问题或建议请直接开 [Issue](https://github.com/yancongya/QuickLook.Plugin.SvgaViewer/issues)，中文或 English 均可。

## 更新日志

见 [CHANGELOG.md](CHANGELOG.md)

## 版权与许可

- [QuickLook](https://github.com/QL-Win/QuickLook) by QL-Win
- [SVGAPlayer-Web](https://github.com/yyued/SVGAPlayer-Web) by YYED (yyued)
- [JSZip](https://github.com/Stuk/jszip) by Stuart Knightley
- 界面设计参考 QuickLook 官方插件（VideoViewer、ImageViewer）
- License: [GPL-3.0](LICENSE)