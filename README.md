# 节点流量统计 客户端（iOS & macOS）

纯原生 **SwiftUI** 客户端（零第三方依赖），包含 **iOS 17+（含 WidgetKit 桌面小组件）** 与 **macOS 14+（主窗口 + 右上角菜单栏）**，对接自建节点流量统计后端，支持深浅色 / 跟随系统主题、持久化 Cookie 会话与完整管理员操作。

> **安全说明**：仓库与 App 内不包含任何 API 密钥、采集令牌、订阅令牌、服务器密码或初始密码；仅通过 HTTPS 请求固定地址 `https://stats.xiaowangyzq.top:8443`，不调用 `/api/collector/*`。

## 核心特性

- **三池独立统计（绝不相加）**：日本主力 666（2,048 GB / 28 日重置）、临时节点 666（1,024 GB / 26 日重置）、店内 Vultr（2,048 GB / 17 日重置，展示账户余额与待扣费）。
- **快速冷启动 & 持久会话**：`HTTPCookieStorage` 持久保存 30 天 Cookie 会话；启动无有效 Cookie 时直接秒进登录页，禁用 HTTP/3 探测避免首屏阻塞；支持 423 登录锁定倒计时与首次登录强制改密。
- **设备管理**：按归属用户筛选、三种排序（本月 / 今日 / 最后在线）、改名、复制订阅链接、二次确认重置订阅链接（兼容 `{device_id, path}` 与 `{ok:true}`）、管理员下载并分享 Clash YAML 配置。
- **管理员功能**：用户增删改查、重置密码、停用/启用、新建设备（支持 `with_home`）、调整设备归属、修正单池实际用量。
- **WidgetKit 桌面小组件（小号 + 中号）**：
  - **小号（Small）**：长按编辑可切换「日本主力 / 临时节点 / 店内 Vultr」单池用量、进度条与重置倒计时。
  - **中号（Medium · 方案 B）**：左栏「日本主力」总池，右栏指定用户今日日本主力用量、最活跃 2 台设备（含在线绿点）及在线设备数（长按编辑可动态选择真实用户名或「全部用户」）。
  - **后台自动刷新**：通过 App Group 共享加密会话，每 **30 分钟**自动向后端拉取最新数据（失败 15 分钟重试），主 App 刷新本月数据时立刻同步。

## macOS 客户端（NodeStatsMac）

- **双形态交互**：
  - **右上角菜单栏（MenuBarExtra）**：支持「图标 + 主力剩余% / 仅图标 / 双行紧凑」三种样式（正常绿色、≥80% 橙色、≥95% 红色），每 5 分钟静默自动刷新，下拉弹窗快速查看三池状态与一键打开主窗口。
  - **原生主窗口**：最小尺寸 `1120 × 720`，包含「流量概览」（日本主力大卡片 + 可隐藏的即将到期节点卡片 + 剩余日均可用 + 用户份额排行 + 设备 Top 6 柱状图 + 在线设备栏）、「设备管理」、「用户管理」与「系统设置」（外观模式、菜单栏样式、开机自启动、是否显示到期不续订节点）。
- **外观跟随系统**：通过 `NSApp.appearance` 原生控制深色 / 浅色 / 跟随系统。
- **DMG 下载**：前往本仓库 **Releases** 页面下载 `节点流量统计.dmg`（Release 构建，ad-hoc 签名）。

## 文档与下载

- 完整架构与设计规范：[DESIGN.md](DESIGN.md)
- 工程编译与自签说明：[NodeStats/README.md](NodeStats/README.md)
- 桌面小组件 HTML 交互视觉稿：[NodeStats-Widgets-Preview.html](NodeStats-Widgets-Preview.html)
- macOS 界面 HTML 交互视觉稿：[NodeStats-macOS-Preview.html](NodeStats-macOS-Preview.html) / [NodeStats-macOS-Overview-Pro.html](NodeStats-macOS-Overview-Pro.html)
- 安装包下载：前往本仓库 **Releases** 页面下载 iOS 未签名 IPA（`NodeStats-unsigned.ipa`）或 macOS 安装镜像（`节点流量统计.dmg`）。

## 目录结构

```text
.
├── DESIGN.md                       # 完整设计与架构说明
├── NodeStats-Widgets-Preview.html     # iOS 小组件 HTML 交互视觉稿
├── NodeStats-macOS-Preview.html       # macOS 初始 HTML 交互视觉稿
├── NodeStats-macOS-Overview-Pro.html  # macOS 升级版 V2 HTML 交互视觉稿
├── NodeStats/                         # iOS 工程（主 App + WidgetKit 扩展）
│   ├── NodeStats.xcodeproj/
│   ├── NodeStats/
│   ├── NodeStatsWidget/
│   ├── Shared/
│   ├── scripts/build-unsigned-ipa.sh
│   └── README.md
├── NodeStatsMac/                      # macOS 工程（主窗口 + 菜单栏）
│   ├── NodeStatsMac.xcodeproj/
│   └── NodeStatsMac/
└── README.md
```
