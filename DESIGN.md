# NodeStats（节点流量统计）设计说明文档

## 1. 产品定位与约束

- **目标平台**：iOS 17.0+ / iPadOS 17.0+（`arm64`）
- **技术栈**：SwiftUI、WidgetKit、AppIntents、Foundation、Security（**零第三方依赖**）
- **外观策略**：默认深色模式（Swiss Minimal Telemetry 风格），完整适配浅色模式与系统动态字体（Dynamic Type）
- **核心约束**：
  - 不修改后端、不使用 WebView 套壳；
  - 三个流量池（`main` / `night` / `vultr`）**永远独立展示，绝不相加**；
  - App 内**不内置**任何 API 密钥、采集令牌、订阅令牌或初始密码；
  - 不调用 `/api/collector/*` 采集器接口。

---

## 2. 系统架构

```mermaid
flowchart LR
    subgraph App["主 App (NodeStats)"]
        UI["SwiftUI Views"]
        VM["ViewModels\n(Login / ChangePW / Stats / Admin)"]
        API["APIClient\nURLSession + async/await"]
    end

    subgraph Shared["App Group (group.top.xiaowangyzq.nodestats)"]
        Store["WidgetDataStore\n(UserDefaults 快照)"]
        Sess["SharedSessionStore\n(.session_token 文件加密保护)"]
    end

    subgraph Widget["WidgetKit 扩展 (NodeStatsWidgetExtension)"]
        Intent["SelectPoolIntent\n(动态用户列表)"]
        Provider["TrafficWidgetProvider\n(30 分钟后台自动刷新)"]
        WViews["Small / Medium(方案 B)"]
    end

    Backend["自建后端\nhttps://stats.xiaowangyzq.top:8443"]

    UI --> VM --> API
    API <--> Backend
    VM --> Store
    API --> Sess
    Store --> Provider
    Sess --> Provider
    Provider <--> Backend
    Intent --> Provider --> WViews
```

### 目录职责

| 目录 | 职责 |
|---|---|
| `NodeStats/App/` | 入口、全局 `AppState`（路由状态机、外观切换、Toast、401/403 全局拦截） |
| `NodeStats/Config/` | 固定 HTTPS 基础地址与版本常量 |
| `NodeStats/Models/` | `Codable` 数据模型与统一数字/时间/金额格式化工具 |
| `NodeStats/Network/` | `APIEndpoints` 与 `APIClient`（统一错误处理、Cookie 持久会话、YAML 下载） |
| `NodeStats/ViewModels/` | `Login`、`ChangePassword`、`Stats`、`Admin` 业务状态管理 |
| `NodeStats/Views/` | 主题 Tokens、通用卡片组件、鉴权页、四大主 Tab 与交互 Sheet |
| `NodeStatsWidget/` | WidgetKit 扩展入口、`AppIntentConfiguration`、小号/中号视图与后台拉取器 |
| `Shared/` | 主 App 与小组件共享的数据模型、快照读写与加密会话存储 |

---

## 3. 视觉 Design Tokens

| 语义 | 深色模式（默认） | 浅色模式 |
|---|---|---|
| 页面背景 `background` | `#0B0F14` | `#F3F5F8` |
| 卡片底色 `cardBackground` | `#121821` | `#FFFFFF` |
| 次级底色 `subtleBackground` | `#18202C` | `#EDF1F5` |
| 主强调色 `accent` | `#2DD4BF` | `#0F766E` |
| 预警色 `warning`（≥80%） | `#F59E0B` | `#B45309` |
| 告急色 `danger`（≥95%） | `#EF4444` | `#DC2626` |
| 在线状态 `online` | `#22C55E` | `#16A34A` |

- **排版规范**：所有流量数字、百分比、金额、倒计时与时间戳均启用 `.monospacedDigit()` 等宽数字；GB 保留两位小数与千分位；百分比保留一位小数。
- **进度条阈值**：`< 80%` 青绿渐变、`80%–94.9%` 琥珀渐变、`≥ 95%` 红色渐变。
- **几何规范**：主卡片圆角 `18pt`，内嵌块圆角 `12pt`，控件圆角 `10pt`，小组件遵循 iOS 17+ `containerBackground` 系统圆角与留白。

---

## 4. 核心业务与鉴权设计

### 4.1 三池独立规则

| 标识 | 名称 | 总量 | 重置日 | 特殊字段 |
|---|---|---|---|---|
| `main` | 日本主力 666（110档） | 2,048 GB | 每月 28 日 | 官方同步 / `throttled` |
| `night` | 临时节点 666 | 1,024 GB | 每月 26 日 | 官方同步 / `throttled` |
| `vultr` | 店内 Vultr | 2,048 GB | 每月 17 日 | 可选 `balance`、`pending_charges`（美元） |

- 重置倒计时直接使用后端 `days_left` 与 `reset_date`，不在客户端自行推算。
- 仅当查看**本月**数据时更新桌面小组件快照，切换历史月份不会覆盖实时展示。

### 4.2 会话与冷启动优化

- **Cookie 会话**：`POST /api/login` 成功后通过 `HTTPCookieStorage.shared` 持久化保存 30 天 `session` Cookie，并同步写入 App Group 私有容器的 `.session_token`（启用 `.completeFileProtectionUntilFirstUserAuthentication` 文件保护，不依赖固定 `TeamID` 前缀，兼容模拟器与万能签自签）。
- **零等待冷启动**：启动时先检查本地是否存在未过期的 `session` Cookie；若无则**立刻进入登录页**，不阻塞等待 `/api/me`。
- **HTTP/3 规避**：请求显式设置 `req.assumesHTTP3Capable = false`，避免部分网络/模拟器环境下因后端 `alt-svc: h3=":8443"` 触发 QUIC 探测卡顿；启动校验 `fetchMe` 超时收敛为 `8s`。
- **异常状态流转**：
  - `401`：清空本地 Cookie、共享会话与小组件快照，自动回登录页。
  - `403` 且 `must_change_password == true`（或提示改密）：强制进入改密页。
  - `423`：解析 `locked_until` 并展示实时锁定倒计时。

### 4.3 订阅重置与管理员操作

- `POST /api/device/subscription/reset` 兼容后端直接返回 `{device_id, path}`，也兼容仅返回 `{ok:true}` 时补拉 `GET /api/device/subscription`。
- 重置订阅链接、删除设备、停用/删除用户等危险操作均强制二次确认（重置文案明确提示旧配置立即断开并需重新导入）。
- 管理员下载 Clash YAML 配置时，解析 `Content-Disposition` 文件名写入临时目录后调用系统分享面板。

---

## 5. 桌面小组件设计（WidgetKit）

基于 **iOS 17 `AppIntentConfiguration`**，仅保留最实用的小号与中号两种尺寸：

1. **小号（Small · 170×170）**
   - 长按「编辑小组件」可在 `日本主力 / 临时节点 / 店内 Vultr` 三个流量池间自由切换。
   - 展示：池短名、本月已用 / 已限速、百分比胶囊、大数字已用 GB、总量、进度条、剩余量与重置倒计时。
2. **中号（Medium · 364×170，方案 B 左右分栏）**
   - **左栏**：固定显示「日本主力」总流量池（已用 / 2,048 GB、百分比徽章、进度条、剩余量、重置倒计时）。
   - **右栏**：指定用户的今日日本主力用量（头像 + 用户名、大数字今日 GB、该用户今日最活跃的 **2 台设备**带在线绿点、在线设备数与更新时间）。
   - 长按「编辑小组件」通过 `WidgetUserQuery` 动态列出真实用户名单（管理员额外包含「全部用户」）。
3. **刷新策略**
   - **主 App 前台同步**：每次刷新本月数据立即写入快照并调用 `WidgetCenter.shared.reloadAllTimelines()`。
   - **后台自动刷新**：推荐并默认采用 **30 分钟**间隔（每天约 48 次，契合 iOS WidgetKit 每日 40–70 次刷新预算，兼顾时效与稳定性）；网络临时失败时保留旧快照并在 **15 分钟**后重试；返回 `401` 时自动清理并回退为「请先登录 App」占位。

---

## 6. 编译、打包与自签

### Xcode 运行
打开 `NodeStats/NodeStats.xcodeproj`，选择 iOS 17+ 模拟器后按 **⌘R** 即可运行与预览小组件。

### 打包未签名 IPA
```bash
cd NodeStats
chmod +x scripts/build-unsigned-ipa.sh
./scripts/build-unsigned-ipa.sh
```
产物输出为 `NodeStats/NodeStats-unsigned.ipa`（Release / `arm64` / 内含 `PlugIns/NodeStatsWidgetExtension.appex`）。

### 万能签自签注意事项
重签时请确认**同时勾选主 App 与 `NodeStatsWidgetExtension` 扩展**，并保留 `group.top.xiaowangyzq.nodestats` 的 App Group 权限，以确保小组件可以正常共享会话与后台自动刷新。
