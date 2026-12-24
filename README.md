<p align="center">
  <img src="assets/app-icon.png" alt="GitHubRepoPulse App Icon" width="128" />
</p>

<h1 align="center">GitHubRepoPulse · GitHub 仓库浮窗</h1>

<p align="center">
  <strong>GitHub Primer Dark 风格的 macOS 原生 Swift 仓库数据浮窗、菜单栏与桌面小组件（三合一）</strong><br/>
  免 Token 公开 / 只读 Token GraphQL 双模式兼容 · 自动过滤 Fork · 双排序切换 · 手动置顶主力仓库 · 原生 WidgetKit 小组件
</p>

<p align="center">
  <img alt="Platform: macOS 14+ Apple Silicon" src="https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-0D1117.svg" />
  <img alt="Swift Native" src="https://img.shields.io/badge/Swift-100%25%20Native-F05138.svg" />
  <img alt="License: MIT" src="https://img.shields.io/badge/License-MIT-3FB950.svg" />
  <a href="https://github.com/YuChiHuaCheng/github-repo-pulse/releases/latest"><img alt="Download Release" src="https://img.shields.io/badge/Download-v1.0.0-58A6FF.svg" /></a>
</p>

---

## 核心特性

- **双模式自动切换**：
  - **免 Token 公开模式**：只填 GitHub 用户名即可开箱使用，走公开 REST 接口查询公开仓库、Star、重点仓库 Release 附件下载数与待处理 Issue（自动控制请求次数，保护 60 次/小时匿名配额）。
  - **Token GraphQL 增强模式**：填入只读 Fine-grained PAT 后自动切换为 GitHub GraphQL API，**1 次请求拉全最多 100 个仓库**，享 5,000 点/小时额度、精准区分纯 Open Issue 与 PR、支持私有仓库与最新待处理 Issue 列表。Token 仅保存在本机 `0600` 权限文件中，支持 `⌘V` 粘贴与一键「粘贴」按钮。
- **纯正 GitHub Primer Dark 视觉风格**：完全遵循 GitHub 深色主题配色（`#0D1117` 画布、`#161B22` 卡片、`#30363D` 边框、`#58A6FF` 仓库蓝、`#E3B341` 收藏星标、`#A371F7` Release 下载、`#3FB950` Open Issue 及官方 Linguist 语言圆点）。
- **聚焦核心项目**：
  - 默认**自动过滤 Fork 仓库**（支持在设置与菜单中随时开关，也支持隐藏已归档仓库）。
  - 支持 **「按收藏数（Star 优先）」** 与 **「按最近更新」** 两种排序一键切换。
  - 支持点击每行左侧图钉图标**手动置顶**主力仓库，置顶项目在浮窗与桌面小组件中始终排在最前。
- **三合一原生体验**：
  - **桌面可置顶浮窗**：顶部展示总收藏、Release 文件下载总数、待处理 Issue 数（含今日增量）；点击仓库名、下载数或 Issue 徽章直达 GitHub 对应页面；展开底部抽屉可浏览全部仓库与最新待处理 Issue 列表；支持新增 Issue macOS 系统通知提醒。
  - **顶部菜单栏常驻**：实时显示 `★ 收藏 · ↓ 下载 · ! Issue` 摘要，设置窗口失焦自动隐藏并保留未保存草稿。
  - **原生 macOS WidgetKit 桌面小组件**：
    - **GitHub 数据总览（小号）**：紧凑展示仓库总数、总收藏、Release 下载数、待处理 Issue 与今日增量。
    - **GitHub 仓库看板（中号 / 大号）**：顶部总览 + 置顶与主力仓库明细（大号同步展示最新待处理 Issue），支持后台独立刷新（Token 模式 15 分钟、公开模式 30 分钟），点击直达主浮窗。

---

## 下载与安装

前往 [GitHub Releases](https://github.com/YuChiHuaCheng/github-repo-pulse/releases) 下载 `GitHubRepoPulse-v1.0.0-macOS-arm64.dmg`，双击挂载镜像后将 **`GitHub仓库浮窗.app`** 拖入右侧 **`Applications`**（应用程序）文件夹即可。

> **签名提示**：本应用采用本地临时签名（Ad-hoc），未经 Apple 开发者公证。首次打开若提示无法验证开发者，请在「系统设置 → 隐私与安全性」中点击「仍要打开」，或执行：
> ```bash
> xattr -dr com.apple.quarantine /Applications/GitHub仓库浮窗.app
> ```

### 添加 macOS 桌面小组件

1. 先运行一次 `GitHub仓库浮窗.app`，输入 GitHub 用户名（或同时粘贴只读 Token）完成首次同步。
2. 在 macOS 桌面空白处右键 → **「编辑小组件」**（或通知中心底部「编辑小组件」），搜索 **「GitHub仓库浮窗」**，将 **「GitHub 数据总览」** 或 **「GitHub 仓库看板」** 拖到桌面即可。

---

## 数据口径说明

- **文件下载数**：统计仓库 Releases 中已发布版本的附件（Release Assets）累计下载次数，不含源码 zip/tarball 或 `git clone`。
- **待处理 Issue 数量**：Token GraphQL 模式下为纯 Open Issue 数量（不含 Pull Request）；免 Token 公开模式下受 REST `open_issues_count` 口径限制包含 PR（界面会明确标注「公开含 PR」，但展开列表仍会自动过滤 PR）。
- **隐私与安全**：应用直连 `https://api.github.com`，无任何第三方中转；可选填入的 Token 仅写入本机 `~/Library/Application Support/GitHubRepoPulse/credentials.json`（权限 `0600`）。

---

## 从源码构建与测试

需 Apple Silicon Mac、macOS 14+ 及 Xcode Command Line Tools（无需安装完整 Xcode）：

```bash
# 一键生成图标、编译主程序与 WidgetKit 扩展、Ad-hoc 签名并注册到系统小组件库
zsh build.sh

# 打包为 macOS DMG 镜像安装包（含 Applications 拖拽快捷方式）
zsh package_dmg.sh

# 运行全量离线单元测试
zsh test.sh

# 运行离线单测 + 真实 GitHub 公开接口联调（可传入任意公开用户名）
zsh test.sh --live YuChiHuaCheng
```

### 源码结构

```text
github-repo-pulse/
├── assets/
│   ├── AppIcon.icns                           # macOS 多分辨率原生应用图标
│   └── app-icon.png                           # 1024px 图标预览
├── scripts/
│   └── generate_icon.swift                    # CoreGraphics GitHub 风格图标生成脚本
├── Sources/
│   ├── GitHubModels.swift                     # 仓库/Issue 模型、过滤/双排序/置顶引擎与日增量计算
│   ├── GitHubService.swift                    # 公开 REST + Token GraphQL 双模式客户端
│   ├── GitHubTheme.swift                      # GitHub Primer Dark 色板与 Linguist 语言配色
│   ├── WidgetShared.swift                     # 主程序与沙盒小组件共享状态与 0600 凭据存储
│   ├── WindowInteraction.swift                # AppKit 浮窗面板、拖动热区与快捷键转发
│   ├── IssueNotifier.swift                    # 新增待处理 Issue 的 macOS 系统通知提醒
│   ├── SettingsView.swift                     # GitHub Settings 风格配置界面与一键粘贴
│   ├── App.swift                              # 浮窗主界面、菜单栏、失焦隐藏与草稿保留调度
│   └── WidgetExtension/
│       └── GitHubWidgetExtension.swift        # WidgetKit 原生桌面小组件（小/中/大号）
├── Tests/                                     # 3 套 Swift 自动化回归测试套件
├── build.sh                                   # 一键编译、打包、签名与 PlugInKit 注册脚本
├── package_dmg.sh                             # 一键生成 macOS DMG 镜像安装包
├── test.sh                                    # 离线单测与 --live 实网联调入口
└── LICENSE                                    # MIT 开源协议
```

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
