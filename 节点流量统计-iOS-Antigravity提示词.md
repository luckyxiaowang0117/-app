# Antigravity 提示词：节点流量统计 iOS App（直接整段复制给 Antigravity）

你是一名资深 iOS 工程师。请为我开发一个完整的、可在 Xcode 打开编译的 iOS App 工程：**节点流量统计**。这是我自建服务器的流量统计客户端，对接已有后端，不要改后端、不要用 WebView 套壳。

随附两个参考文件（我会同时提供）：
- `节点流量统计-index.html`：现有网页版前端，UI 布局、文案、字段含义以它为准；
- `节点流量统计-app.py`：现有后端源码，接口以它为准。**只读参考，不要把其中任何密钥、令牌、初始密码写进 App。**

## 一、技术要求

- SwiftUI 原生开发，iOS 17+，Swift 5.9+，不引入第三方依赖（只用 Foundation / SwiftUI / Security）。
- 完整 Xcode 工程（.xcodeproj + 全部源码 + Assets + Info.plist），能在 Mac 上直接打开编译；最终交付**未签名 IPA**（我用万能签自签一年），并附打包命令说明。
- 中文 UI；深色模式为默认外观（参考网页版深色卡片风格），同时适配浅色模式；支持动态字体。
- 网络层用 URLSession + async/await，Codable 解码；所有请求带 Cookie 会话（见下）。
- 代码结构清晰：Models / APIClient / ViewModels / Views 分文件，不要一个文件堆全部。

## 二、后端与鉴权（关键）

- 基础地址固定：`https://stats.xiaowangyzq.top:8443`（做成常量，设置页可查看但默认不可改；如做可改需校验 https）。
- 登录是 **Cookie 会话**：`POST /api/login`，JSON body `{"username":"...","password":"..."}`，成功返回 `{"username","role","must_change_password"}` 并通过 `Set-Cookie: session=...` 下发会话（30 天有效）。App 必须用 `HTTPCookieStorage` 持久保存 Cookie，重启后免登录；启动时先调 `GET /api/me` 校验会话，401 则回登录页。
- **App 内绝不内置任何 API 密钥、采集令牌、订阅令牌、服务器密码**；666/Vultr 官方用量由后端同步，App 只读后端接口。
- 错误统一格式 `{"error":"中文提示"}`，App 直接把 error 文案展示给用户；登录失败有锁定机制，423 时展示锁定提示（含 locked_until）。
- `must_change_password=true` 时强制进入改密页：`POST /api/change-password`，body `{"old_password","new_password"}`（新密码至少 8 位）；改密成功后进主页。
- 退出登录：`POST /api/logout`，并清除本地 Cookie。

## 三、接口清单（全部已存在，照此对接，不要臆造）

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/health` | `{"ok":true}`，连通性检查 |
| POST | `/api/login` | 登录，见上 |
| POST | `/api/logout` | 退出 |
| GET | `/api/me` | `{username, role, must_change_password}`，role 为 `admin` 或 `user` |
| POST | `/api/change-password` | 改密 |
| GET | `/api/months` | `{months:["2026-12",...]}` 最近 12 个月 |
| GET | `/api/stats?month=YYYY-MM` | 主数据，结构见下 |
| GET | `/api/device/subscription?device_id=ID` | `{device_id, path:"/sub/xxxx"}`，完整订阅链接 = 基础地址 + path |
| POST | `/api/device/subscription/reset` | body `{device_id}`，重置订阅链接**并轮换设备凭证，旧配置立即断开**；返回 `{ok:true}` 后需重新拉订阅链接 |
| POST | `/api/device/rename` | body `{device_id, name}`，设备改名（≤40 字） |
| GET | `/api/admin/users` | 管理员：用户列表 `[{username, role, enabled, must_change_password, device_count, month_gb, month_gb_night}]` |
| POST | `/api/admin/users` | 管理员建用户 `{username, role}` |
| POST | `/api/admin/users/reset-password` | `{username}` |
| POST | `/api/admin/users/set-enabled` | `{username, enabled}` |
| POST | `/api/admin/users/delete` | `{username}` |
| POST | `/api/admin/device/create` | `{username, name, with_home}`，返回 `{ok, device_id}` |
| POST | `/api/admin/device/assign` | `{device_id, username}` 调整归属 |
| POST | `/api/admin/device/set-enabled` | `{device_id, enabled}` 停用/启用 |
| POST | `/api/admin/device/delete` | `{device_id}` |
| POST | `/api/admin/pool/set-used` | `{server, month, used_gb}` 修正实际用量，server ∈ main/night/vultr |
| GET | `/api/admin/device/config?device_id=ID` | 管理员下载 Clash YAML 配置文件（保存/分享） |

注意：`/api/collector/*` 是服务器采集器接口，App **不要**调用。

## 四、核心数据结构与三池规则（最重要）

`GET /api/stats` 返回：
```json
{
  "username": "xiaowang", "role": "admin", "month": "2026-12",
  "updated_at": "ISO时间",
  "pools": {
    "main":  {池对象}, "night": {池对象}, "vultr": {池对象}
  },
  "summary": {"today_gb":0,"month_gb":0,"online_devices":0,"total_devices":0},
  "summaries": {"main":{"today_gb":0,"month_gb":0},"night":{...},"vultr":{...}},
  "devices": [ {设备对象} ]
}
```

三个流量池**永远分开显示、绝不相加**（不同服务器、不同重置日）：
- `main`：日本主力 666（110档），总量 2048 GB，每月 28 日重置；
- `night`：临时节点 666，总量 1024 GB，每月 26 日重置；
- `vultr`：店内 Vultr，总量 2048 GB，每月 17 日重置（此池可能带 `balance` 余额、`pending_charges` 待扣费，美元）。

池对象字段：`server, label, total_gb, used_gb, collected_gb, baseline_gb, manual_calibrated, source("official"|"collector"), reset_day, reset_date, days_left`；官方来源时另有 `official_used_gb, official_remaining_gb, official_reset_at, official_fetched_at, throttled`。用量大数字用 `used_gb / total_gb`，进度条百分比 = used/total，剩余 = total-used；标注来源（官方用量·5分钟同步 / 采集量）、重置倒计时 `days_left` 天与 `reset_date`。**倒计时直接用后端 days_left，不要自己算。**

设备对象：`device_id, name, owner, last_seen, online, enabled, with_home`，及
`servers: { main:{today_gb,month_gb,upload_month_gb,download_month_gb}, night:{...}, vultr:{...} }`。
设备卡三行标签固定：**日本主力 / 临时节点 / 店内节点**，各显示本月与今日 GB，互不相加。顶层旧字段 `today_gb/month_gb` 等同 main，可忽略，优先用 servers。

普通用户只能看到自己设备；管理员看到全部。权限以后端为准，App 按 role 隐藏管理员入口即可。

## 五、页面与功能

1. **登录页**：用户名、密码、登录按钮；记住用户名；错误/锁定提示；加载状态。
2. **改密页**：首次登录强制改密时出现。
3. **主页（流量）**：顶部月份切换（用 /api/months，默认本月）；三张池卡纵向排列（日本主力、临时节点、店内 Vultr），样式参考网页版：大数字已用/总量、进度条、百分比、今日用量、剩余、官方来源标注、重置倒计时；管理员在每张池卡有「修正实际用量」入口。下拉刷新；显示 updated_at。
4. **设备页**：设备列表（管理员可按用户筛选、按本月用量排序），每卡：设备名、归属、在线状态（绿点+刚刚/x分钟前/从未在线）、日本主力大数字、三行分节点本月/今日；操作：复制订阅链接（调 subscription 接口拼完整链接写入剪贴板并 toast）、重置链接（**二次确认，文案须写明：重置后旧配置立即断开连接，必须用新订阅链接重新导入**）、改名、下载配置（管理员，保存 YAML 并可分享）；管理员另有停用/启用、删除（二次确认）、调整归属。
5. **管理页（仅 admin）**：用户列表（角色、启用状态、设备数、本月用量）；新建用户、重置密码、停用/启用、删除用户；新建设备（选归属用户、设备名、是否含家宽节点 with_home）。
6. **设置页**：当前账号与角色、修改密码、退出登录、服务器地址展示、App 版本。

## 六、体验细节

- 下拉刷新 + 手动刷新按钮；请求失败显示中文错误与重试，不白屏。
- 401 自动回登录页；离线时提示网络错误。
- 复制订阅链接成功给明确反馈；危险操作（重置链接、删除设备/用户）必须二次确认。
- 数字格式：GB 保留两位小数、千分位；百分比一位小数。
- 图标用 SF Symbols；App 图标给一个简洁的流量/节点主题占位图标（1024px）。
- 不要任何统计埋点、广告、第三方 SDK。

## 七、交付要求

1. 完整工程源码，能在 Xcode 直接编译运行（模拟器可跑，登录真实后端验证）。
2. 打包未签名 IPA 的步骤/脚本（archive 后 Payload 打包法），产物名 `NodeStats-unsigned.ipa`。
3. README：工程结构、如何编译、如何打包 IPA、接口对接说明。
4. 自测清单：登录、三池显示、月份切换、设备列表、复制/重置订阅链接、管理员功能、改密、退出、401 回登录。

先给我工程结构和页面规划，确认后再写全部代码；写代码时接口字段严格按上文，不要臆造后端没有的字段。
