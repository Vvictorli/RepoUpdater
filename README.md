# RepoUpdater

<p align="center">
  <img src="Assets/RepoUpdaterIconMaster.png" width="128" height="128" alt="RepoUpdater 图标">
</p>

<p align="center">
  一个原生 macOS 应用，通过 Sparkle 更新源与 GitHub Releases 管理已安装 App 的更新。
</p>

> [!IMPORTANT]
> RepoUpdater 当前处于早期开发阶段。安装前会校验 Bundle Identifier 与代码签名，但更新重要软件前仍建议保留备份。

## 功能概览

- 管理已安装的 `.app`，并绑定对应的 GitHub 仓库。
- 启动时无感刷新已管理应用，侧边栏和 Dock 徽标显示可用更新数量。
- 启动、回到窗口及检查更新前同步本地安装状态，确认已删除的应用会移出管理列表并同步更新数量；不删除磁盘文件、不加入排除项。忙碌中的应用和无法读取的目录暂不清理。
- 管理列表支持应用置顶，并自动将需要更新的应用排在前面。
- 扫描 `/Applications` 与 `~/Applications`，优先识别内置 Sparkle 更新源，不可用时再匹配 GitHub。
- 首页与详情页以紫色 GitHub、青绿色 Sparkle 标签区分来源，两类应用共用置顶、更新排序和排除功能。
- 管理列表右键“更新来源”可按应用选择自动（GitHub 优先）、仅 GitHub 或仅 Sparkle；选择后保存并立即检查。强制来源不自动回退，缺少地址会提示错误。
- 支持手动指定仓库、批量添加、批量排除和恢复排除项。
- 显示 GitHub Release 中可用的 DMG、ZIP、PKG 与 7Z 文件。
- 根据当前 Mac 或用户选择的架构对发布文件排序。
- 显示实时下载进度，并允许从详情页或右键菜单取消。
- 自动安装 DMG/ZIP 中的 `.app`；将 PKG/7Z 下载到指定目录。
- 替换应用前验证 Bundle Identifier 与原应用的 designated code requirement。
- 安装失败时尝试从临时备份恢复原应用。
- GitHub Access Token 只保存在当前 Mac 的 Keychain 中。

## 系统要求

| 项目 | 要求 |
| --- | --- |
| 操作系统 | macOS 15.0 或更高版本 |
| 处理器 | Apple Silicon 或 Intel |
| 源码构建 | Xcode 16+、Swift 6.0+ |
| 网络 | 可访问 GitHub API 和 Release 下载地址 |

## 安装

### 从 Release 安装

项目发布 Release 后，可从仓库的 **Releases** 页面下载构建产物。首次打开自行构建或未公证版本时，macOS 可能显示开发者或安全提示。

> 当前仓库暂无可下载的 Release。只有在 GitHub 创建 Release 并上传应用产物后，此方式才可用。

### 从源码构建

```bash
git clone https://github.com/Vvictorli/RepoUpdater.git
cd RepoUpdater
swift test
./Scripts/build-app.sh
open .build/RepoUpdater.app
```

构建产物位于 `.build/RepoUpdater.app`。本地脚本使用 ad-hoc 签名，适合开发测试，不等同于 Developer ID 签名、公证或 Mac App Store 分发。

也可以在 Xcode 中直接打开 `Package.swift`。应用图标母版、Asset Catalog 和 ICNS 位于 `Assets/`。

## 快速开始

### 手动添加应用

1. 点击侧边栏工具栏中的 `+`。
2. 选择一个已安装的 `.app`。
3. 输入 `owner/repository` 或完整的 GitHub 仓库地址。
4. 添加后，RepoUpdater 会读取仓库 Release 并检查版本。

```text
jipika/WaifuX
https://github.com/jipika/WaifuX
```

### 自动发现应用

1. 点击工具栏中的放大镜按钮。
2. RepoUpdater 扫描 `/Applications` 和 `~/Applications`。
3. 自动排除 Mac App Store 应用、Apple 系统应用、已管理应用和设置中的排除项。
4. 优先读取应用 `Info.plist` 中的 `SUFeedURL` 并验证 Sparkle appcast；不可用时再按内嵌链接与名称匹配 GitHub。内置源可用时不采用 GitHub 搜索缓存，也不占用搜索名额。
5. 确认更新源后批量添加，也可以手动指定 GitHub 仓库或排除应用。

Sparkle 识别不占用 GitHub 搜索名额，也不需要 GitHub Token。支持公开 HTTPS appcast，兼容新旧版本字段，优先比较内部构建号；构建号相同或无法比较时，再比较显示版本。过滤测试渠道、增量补丁和不适合当前 macOS 的版本。已管理应用优先检查已绑定的 GitHub；确认没有可用发布时才回退 Sparkle，网络错误或限流不会触发回退。首页显示实际使用的来源。

GitHub 检查包含测试版。若本机只记录 `2.0.0`，而远端为 `2.0.0-beta.16`，无法判断本机具体 beta 编号，会单独显示测试版提示、允许下载到本地，但不自动替换，也不计入确定可更新数量。

**Sparkle 当前仅检查更新、下载安装包到设置的下载目录，不自动替换应用。** 本工具没有集成原应用的 Sparkle 签名验证、安装代理和自定义更新逻辑，建议通过原应用的“检查更新”完成安装。动态设置的 feed、需要登录的源、纯 HTTP 源和自定义更新协议暂不支持；Sparkle 并不代表应用开源。

单项排除、批量排除及设置中的恢复操作同时适用于 Sparkle 和 GitHub。

排除项页面会后台核对 `/Applications` 和 `~/Applications`，默认隐藏未找到的应用，但保留其排除偏好。可勾选“显示未找到”查看，或确认后清理记录；不删除应用文件。扫描不完整时，不隐藏或清理无法确认的记录。

未配置 GitHub Token 时，每次扫描最多自动搜索前 10 个没有内嵌仓库信息的应用；其他应用仍可逐个点击“查找”或手动指定。

### 检查和安装更新

1. 选择侧边栏中的应用。
2. 点击右上角刷新按钮，或使用 `Command-R` 检查全部应用。
3. 有新版本时，在详情页选择发布文件。
4. GitHub 的 DMG/ZIP 点击“下载并安装”；PKG/7Z 和所有 Sparkle 安装包点击“下载到本地”。
5. 下载、验证或安装期间可以取消操作。

安装成功后会重新读取目标 `.app` 的版本号并刷新状态。

## 发布文件规则

| 格式 | 行为 | 说明 |
| --- | --- | --- |
| `.dmg` | 自动安装 | 只读挂载，查找其中的 `.app`，验证后替换 |
| `.zip` | 自动安装 | 使用系统 `ditto` 解压，查找 `.app`，验证后替换 |
| `.pkg` | 仅下载 | 保存到设置的下载位置，不自动执行安装器 |
| `.7z` | 仅下载 | 保存到设置的下载位置，不自动解压 |

RepoUpdater 会过滤明显面向其他平台的文件名，例如 Linux、Windows/Win、iOS 和 Android 包，同时保留 `macOS`、`darwin`、`arm64`、`aarch64`、`universal` 与 `x86_64` 等 macOS 标记。

### 架构偏好

可在“设置 → 通用 → 安装包”选择：

- 自动（跟随当前 Mac）
- Apple Silicon（arm64 / aarch64）
- 通用（Universal）
- Intel（x86_64）

架构偏好只决定推荐顺序，不会隐藏同一 Release 中其他可用的 macOS 发布文件。

## 更新与安全流程

```text
读取 GitHub Release
        ↓
选择并下载发布文件
        ↓
挂载 DMG / 解压 ZIP
        ↓
查找候选 .app
        ↓
校验 Bundle Identifier
        ↓
校验原应用的指定代码要求
        ↓
备份并替换原应用
        ↓
重新读取已安装版本
```

安全边界：

- 只连接用户指定或确认的 GitHub 仓库。
- 在 GitHub 返回的前 100 个 Release 中选择版本最高的可用发布，包含测试版、排除草稿；Ghostty 使用其官方 `tip` Release 通道。
- 候选 App 的 Bundle Identifier 必须与已安装 App 一致。
- 候选 App 必须满足原应用的 designated code requirement。
- 不绕过 Gatekeeper，不修改 macOS 安全设置。
- 更新 `/Applications` 中没有写入权限的应用时会请求管理员授权。
- 未签名、签名损坏或开发者身份变化的应用会被拒绝自动替换。
- PKG 不会自动执行，7Z 不会自动解压。

## GitHub Access Token

Token 不是必需项，主要用于提高公开 GitHub API 请求额度，并解除每次自动发现只搜索 10 个应用的产品限制。

1. 打开“RepoUpdater → 设置 → GitHub”。
2. 点击“申请 GitHub Access Token”。
3. 登录 GitHub，将 Token name 填写为 `RepoUpdater` 并设置合理的过期时间。
4. 本应用只查询公开仓库，不需要仓库写入或管理权限。
5. 生成后立即复制 Token，粘贴到 RepoUpdater 并点击“验证并保存”。

Token 会保存在 macOS Keychain：

```text
Service: com.repoupdater.github
Account: github-access-token
```

RepoUpdater 不会把 Token 写入项目文件或普通偏好设置。即使配置 Token，应用仍会遵守 GitHub API 限流。

## 设置

- **通用**：登录时启动、外观、Dock 更新数量、启动检查、架构偏好和下载位置。
- **GitHub**：验证、保存或移除 Access Token。
- **排除项**：查看、单独恢复或全部恢复扫描排除项。
- **关于**：查看应用版本与安装能力。

正在管理的应用可以通过右键菜单选择“排除并停止管理”。

## 本地数据

| 数据 | 默认位置 |
| --- | --- |
| 已管理应用 | `~/Library/Application Support/RepoUpdater/apps.json` |
| 扫描排除项 | `~/Library/Application Support/RepoUpdater/discovery-exclusions.json` |
| GitHub Token | macOS Keychain |
| PKG/7Z 下载 | `~/Downloads`，可在设置中更改 |
| 更新临时文件 | 系统临时目录，操作结束或取消后清理 |

应用列表和排除项只保存在本机，目前不提供云同步。

## 开发

### 测试与构建

```bash
swift test
./Scripts/build-app.sh
codesign --verify --deep --strict .build/RepoUpdater.app
plutil -lint .build/RepoUpdater.app/Contents/Info.plist
```

### 项目结构

```text
RepoUpdater/
├── Assets/                     # AppIcon、ICNS 和图标母版
├── Scripts/build-app.sh        # 本地 .app 构建脚本
├── Sources/RepoUpdater/
│   ├── Models/                 # 应用、Release、偏好和进度模型
│   ├── Services/               # GitHub、扫描、下载、验证和安装逻辑
│   ├── Views/                  # SwiftUI 界面
│   ├── AppStore.swift          # 主状态与操作协调
│   └── RepoUpdaterApp.swift    # 应用入口
├── Tests/RepoUpdaterTests/     # Swift Testing 测试
└── Package.swift
```

## 当前限制

- 仅支持公开 GitHub 仓库。
- 当前采用用户确认更新，不提供完全无人值守安装。
- 版本比较提取 tag 中的数字段，适合常见 SemVer 风格版本。
- Release 必须直接附带 DMG、ZIP、PKG 或 7Z 文件。
- DMG/ZIP 内必须包含可识别的 `.app`。
- PKG 与 7Z 只下载，不自动安装或解压。
- 自动仓库匹配基于启发式评分，添加前需要用户确认。
- 本地构建产物未进行 Developer ID 签名与 Apple 公证。

## 发布 Release

GitHub Release 与 Git 提交/推送是独立的：把源码推送到 GitHub 不会自动创建 Release。

正式 Release 通常还需要：

1. 使用 Developer ID Application 证书签名应用。
2. 通过 Apple Notary Service 公证并 stapling。
3. 将 `.app` 打包为 ZIP 或 DMG。
4. 创建版本标签，例如 `v0.1.0`。
5. 在 GitHub 创建 Release，并上传安装包和校验文件。

当前 `Scripts/build-app.sh` 只生成适合本地测试的 ad-hoc 签名 `.app`，不应直接视为正式分发流程。

## 许可证

当前仓库尚未添加开源许可证。在添加 `LICENSE` 之前，源代码默认保留全部权利；即使仓库公开，也不代表自动获得复制、修改或再分发许可。
