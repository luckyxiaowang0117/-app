# 节点流量统计 iOS App（NodeStats）

纯原生 **SwiftUI + WidgetKit** 客户端（iOS 17+，Swift 5.9+，零第三方依赖），对接自建节点流量统计后端，支持深色/浅色主题、动态字体、持久化 Cookie 会话、完整管理员操作与可后台自动刷新的桌面小组件。

> **安全说明**：App 内不包含任何 API 密钥、采集令牌、订阅令牌或初始密码；仅连接固定 HTTPS 地址 `https://stats.xiaowangyzq.top:8443`，不调用 `/api/collector/*`。
> 完整架构与设计规范请参阅根目录 [DESIGN.md](../DESIGN.md)。

---

## 一、工程结构

```text
NodeStats/
├── NodeStats.xcodeproj/              # Xcode 工程（含主 App 与 Widget 扩展）
├── NodeStats/
│   ├── App/                          # 入口、全局路由、401/403 处理与外观偏好
│   ├── Config/                       # 固定基础地址与版本常量
│   ├── Models/                       # Codable 模型与格式化工具
│   ├── Network/                      # URLSession + async/await + HTTPCookieStorage
│   ├── ViewModels/                   # Login / ChangePassword / Stats / Admin
│   ├── Views/                        # Theme / Components / Auth / Main / Sheets
│   ├── Assets.xcassets/              # 1024px 图标与主色
│   ├── NodeStats.entitlements        # App Group 权限
│   └── Info.plist
├── NodeStatsWidget/
│   ├── NodeStatsWidgetBundle.swift   # WidgetBundle 入口
│   ├── PoolSelectionIntent.swift     # 小号选池 / 中号动态选用户 Intent
│   ├── NodeStatsWidget.swift         # 小号/中号(方案B)视图与 30 分钟后台刷新
│   ├── NodeStatsWidget.entitlements  # App Group 权限
│   └── Info.plist
├── Shared/
│   └── WidgetSnapshot.swift          # 共享快照模型与加密会话存储
└── scripts/
    └── build-unsigned-ipa.sh         # 未签名 IPA 打包脚本
```

---

## 二、在 macOS / Xcode 中运行测试

1. 双击打开 `NodeStats/NodeStats.xcodeproj`。
2. 在顶部选择任意 iOS 17+ 模拟器（如 `iPhone 16` / `iPhone 17`）。
3. 点击 **Run (⌘R)** 编译并启动即可连接真实后端 `https://stats.xiaowangyzq.top:8443` 测试。

---

## 三、打包未签名 IPA（需后续自签时使用）

```bash
cd NodeStats
chmod +x scripts/build-unsigned-ipa.sh
./scripts/build-unsigned-ipa.sh
```

完成后会在 `NodeStats/NodeStats-unsigned.ipa` 生成未签名 IPA，可直接导入万能签等工具签名安装。

---

## 四、已对接接口清单

- `GET /api/health`
- `POST /api/login` / `POST /api/logout` / `GET /api/me` / `POST /api/change-password`
- `GET /api/months` / `GET /api/stats?month=YYYY-MM`
- `GET /api/device/subscription?device_id=ID`
- `POST /api/device/subscription/reset`（兼容返回 `{device_id, path}` 或 `{ok:true}` 后重新拉取）
- `POST /api/device/rename`
- `GET /api/admin/users` / `POST /api/admin/users`
- `POST /api/admin/users/reset-password` / `set-enabled` / `delete`
- `POST /api/admin/device/create` / `assign` / `set-enabled` / `delete`
- `POST /api/admin/pool/set-used`
- `GET /api/admin/device/config?device_id=ID`（下载 YAML 并唤起系统分享）

---

## 五、自测清单

- [ ] **登录与会话**：正确登录、记住用户名、错误提示、423 锁定倒计时、重启 App 自动免登录
- [ ] **首次改密**：`must_change_password=true` 时强制进入改密页，修改后进入主页
- [ ] **三池独立显示**：日本主力（2048GB/28日）、临时节点（1024GB/26日）、店内 Vultr（2048GB/17日，含余额/待扣费），互不相加
- [ ] **月份切换**：切换历史月份查看数据，显示「历史月份」标识；下拉刷新与右上角刷新
- [ ] **设备列表**：管理员按用户筛选、排序切换（本月/今日/最后在线）、三行分节点明细、改名
- [ ] **订阅链接**：复制完整订阅链接到剪贴板并提示；重置链接二次确认且提示断开重导
- [ ] **管理员功能**：修正池实际用量、下载并分享 YAML 配置、调整归属、停用/启用、删除设备与用户、新建用户/设备、重置用户密码
- [ ] **设置与退出**：外观切换（深色/浅色/跟随系统）、连通性检查、主动改密、退出登录清除 Cookie
- [ ] **异常兜底**：会话失效（401）自动跳回登录页；离线时显示中文错误与重试按钮
