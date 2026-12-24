<p align="center">
  <img src="assets/app-icon.png" alt="GitHubRepoPulse App Icon" width="128" />
</p>

<h1 align="center">GitHubRepoPulse · GitHub 仓库浮窗</h1>

<p align="center">
  <strong>把你的 GitHub 仓库数据放到 macOS 桌面上 · 纯原生三合一看板</strong><br/>
  不用反复打开浏览器，扫一眼桌面或菜单栏，即可实时掌握所有项目的收藏数、Release 下载数与待处理 Issue
</p>

<p align="center">
  <img alt="Platform: macOS 14+ Apple Silicon" src="https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-0D1117.svg" />
  <img alt="Swift Native" src="https://img.shields.io/badge/Swift-100%25%20Native-F05138.svg" />
  <img alt="License: MIT" src="https://img.shields.io/badge/License-MIT-3FB950.svg" />
  <a href="https://github.com/YuChiHuaCheng/github-repo-pulse/releases/latest"><img alt="Download DMG" src="https://img.shields.io/badge/Download-v1.0.0%20DMG-58A6FF.svg" /></a>
  <a href="#sponsor"><img alt="请作者喝杯咖啡" src="https://img.shields.io/badge/%E8%AF%B7%E4%BD%9C%E8%80%85%E5%96%9D%E6%9D%AF%E5%92%96%E5%95%A1-Sponsor-FFDD00?style=flat&logo=buymeacoffee&logoColor=FFDD00&labelColor=222222" /></a>
</p>

---

## 效果预览

### 1. macOS 原生桌面小组件（小 / 中 / 大号）

<p align="center">
  <img src="assets/preview-widgets.png" alt="GitHubRepoPulse 原生 macOS 桌面小组件（小号总览 / 中号仓库看板 / 大号仓库与待处理 Issue）" width="820" />
</p>
<p align="center">
  <sub>小号「GitHub 数据总览」 · 中号「GitHub 仓库看板」 · 大号「仓库看板与待处理 Issue」（主程序关闭亦可后台独立刷新）</sub>
</p>

### 2. 桌面可置顶浮窗 & 账号偏好设置

<p align="center">
  <img src="assets/preview-hud.png" alt="GitHubRepoPulse 桌面浮窗实拍" width="350" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="assets/preview-settings.png" alt="GitHubRepoPulse 账号与偏好设置" width="420" />
</p>
<p align="center">
  <sub>左：GitHub Primer Dark 风格桌面浮窗 · 右：双模式账号与展示偏好设置</sub>
</p>

- **一眼看清三大核心指标**：顶部直接聚合展示所有非 Fork 仓库的 **总收藏数（Stars）**、**Release 文件累计下载数** 与 **待处理 Issue 数量**，并自动记录今日基准显示当日增量，正反馈拉满。
- **原汁原味的 GitHub 深色美学**：严格沿用 GitHub Primer Dark 视觉语言（`#0D1117` 画布、`#161B22` 卡片、`#30363D` 细边框、`#E3B341` 收藏星标、`#A371F7` 下载数、`#3FB950` Open Issue 及官方语言圆点），放在 macOS 桌面上克制耐看。
- **点击直达，拒绝无效翻找**：点击仓库名直达项目主页，点下载数直达 Releases 页面，点绿色 Issue 徽章直达该仓库的 Issues 列表；展开底部抽屉可一览全部仓库与最新待处理 Issue。

---

## 核心产品能力

| 能力 | 说明 |
|---|---|
| **桌面浮窗 + 菜单栏 + 原生小组件三合一** | 既可作为置顶桌面浮窗常驻视线角落，也在 macOS 顶部菜单栏实时显示 `★ 收藏 · ↓ 下载 · ! Issue` 摘要，同时内置系统原生 WidgetKit 桌面小组件（小号数据总览 / 中号仓库看板 / 大号仓库与待处理 Issue）。 |
| **双模式自由切换，零门槛也能用** | ① **免 Token 公开模式**：只需填一个 GitHub 用户名即可立即查看公开仓库；<br>② **只读 Token 增强模式**：粘贴只读 Personal Access Token 后自动切换至 GraphQL 接口，1 次请求拉全最多 100 个仓库，5,000 点/小时超高额度，精准区分纯 Issue 与 PR，并支持查看私有仓库。 |
| **自动过滤 Fork，聚焦原创主力项目** | 默认自动过滤 Fork 仓库，不被随手 Fork 的冷门项目稀释数据；同时支持一键隐藏已归档（Archived）仓库。 |
| **双排序切换 + 手动置顶** | 支持在 **「按收藏数（Star 优先）」** 与 **「按最近更新」** 之间一键切换排序；点击每行左侧图钉即可手动置顶最关注的主力仓库，浮窗与桌面小组件同步生效，置顶项目永远排在最前。 |
| **新 Issue 系统提醒** | 开启提醒后，当名下仓库出现新增待处理 Issue 时自动发送 macOS 系统横幅通知，不错过用户的反馈与 Bug 报告。 |
| **不打扰的交互细节** | 设置窗口不强制抢占置顶，点击窗口外部自动隐藏且**自动保留未保存的填写草稿**；输入框支持原生 `⌘V` 粘贴与一键「粘贴」按钮；主浮窗支持自由拖拽并自动记忆屏幕位置。 |
| **原生轻量、隐私安全** | 100% 纯 Swift 原生构建，无 Electron 运行时，不占 Dock 栏；所有请求直连 `https://api.github.com`，无任何第三方中转，Token 仅存本机 `0600` 权限文件中。 |

---

## 两种模式怎么选？

| 对比维度 | 免 Token（公开模式） | 填入只读 Token（GraphQL 增强模式） |
|---|---|---|
| **上手方式** | 只填 GitHub 用户名，开箱即用 | 在设置中点击「生成只读 Token」并一键粘贴 |
| **每小时请求额度** | 60 次 / 小时（匿名共享 IP 额度） | **5,000 点 / 小时**（每次全量刷新仅消耗 ~1 点） |
| **待处理 Issue 口径** | 包含 PR（界面会明确标注「公开含 PR」） | **纯 Open Issue**（精准剔除 PR），并拉取最新 Issue 标题 |
| **私有仓库支持** | 仅公开仓库 | 支持开启/关闭私有仓库统计 |
| **小组件独立刷新间隔** | 每 30 分钟后台刷新 | 每 15 分钟后台刷新 |

---

## 下载与安装

### 1. 安装客户端

前往 [Releases 页面](https://github.com/YuChiHuaCheng/github-repo-pulse/releases/latest) 下载 **`GitHubRepoPulse-v1.0.0-macOS-arm64.dmg`**，双击打开镜像后将 **`GitHub仓库浮窗.app`** 拖入右侧 **`Applications`**（应用程序）文件夹即可。

> **首次打开提示**：本应用为免费开源项目，使用本地 Ad-hoc 签名而未购买 Apple 开发者公证。如 macOS 提示无法验证开发者，请在「系统设置 → 隐私与安全性」中点击「仍要打开」，或在终端执行一次：
> ```bash
> xattr -dr com.apple.quarantine /Applications/GitHub仓库浮窗.app
> ```

### 2. 添加 macOS 桌面小组件

1. 先运行一次 `GitHub仓库浮窗.app`，在浮窗或设置里填好 GitHub 用户名（可选粘贴只读 Token）完成首次数据同步。
2. 在 macOS 桌面空白处右键 → **「编辑小组件」**（或通知中心底部「编辑小组件」），搜索 **「GitHub仓库浮窗」**。
3. 按需拖出以下小组件到桌面：
   - **GitHub 数据总览（小号）**：展示仓库数、总收藏、Release 下载数、待处理 Issue 与今日增量。
   - **GitHub 仓库看板（中号 / 大号）**：顶部数据总览 + 置顶与主力仓库排行（大号同步展示最新待处理 Issue）。

---

## 常用操作指南

- **配置与切换模式**：点击浮窗左上角账号胶囊，或从顶部菜单栏进入 **「账号与偏好设置…」**。
- **手动置顶主力仓库**：点击任意仓库行最左侧的图钉图标即可置顶/取消置顶，置顶项目在浮窗与桌面小组件中始终居首。
- **切换排序方式**：点击顶部星标/时钟图标，或仓库列表右侧的 `Star 优先 / 最近更新` 按钮即可一键切换。
- **展开全部仓库与 Issue**：点击浮窗底部的 **「展开全部仓库与待处理 Issue」**，可滚动浏览所有仓库或切换至「待处理 Issue」标签直达每条 Issue。
- **隐藏与唤起浮窗**：点右上角 `−` 可将浮窗收起到顶部菜单栏，随时通过菜单栏或点击桌面小组件重新唤起；按住顶部中间横线区域可自由拖动浮窗位置。

---

## 常见问题

### 文件下载数统计的是哪些数据？
统计你名下仓库 **Releases 中已发布版本的附件（Release Assets）累计下载次数**（如 `.dmg`、`.exe`、`.zip` 安装包），不包含源码打包下载或 `git clone`。

### 填入只读 Token 安全吗？需要勾选什么权限？
完全安全。本应用无任何后端服务，Token 仅以仅本人可读写的 `0600` 权限保存在你本机的 `~/Library/Application Support/GitHubRepoPulse/credentials.json` 中，仅在直连 `https://api.github.com` 时使用。
如果你只需查询公开仓库的精准纯 Issue 与高额度，生成 Fine-grained PAT 时保持默认公开只读权限即可；如需同时统计私有仓库，勾选对应仓库的只读 Metadata / Contents / Issues 权限即可。

---

<details>
<summary>开发者从源码构建与测试（展开查看）</summary>

需 Apple Silicon Mac、macOS 14+ 及 Xcode Command Line Tools（无需安装完整 Xcode）：

```bash
# 编译主程序与 WidgetKit 扩展、生成图标并注册到系统小组件库
zsh build.sh

# 打包为 macOS DMG 镜像安装包
zsh package_dmg.sh

# 运行离线回归测试（附加 --live <username> 可进行实网联调）
zsh test.sh
```

</details>

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。

---

<a id="sponsor"></a>

## 请作者喝杯咖啡 ☕

本项目完全免费、纯原生开源。如果这个桌面小组件让你的开源维护更有成就感，欢迎点个 **Star** 支持，也可以扫码请我喝杯咖啡～

<p align="center">
  <img src="assets/sponsor-wechat.jpg" alt="微信赞赏码" height="220" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="assets/sponsor-alipay.jpg" alt="支付宝收款码" height="220" />
</p>
<p align="center">
  <sub>微信赞赏（左） · 支付宝（右）</sub>
</p>
