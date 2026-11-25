# 汇记账（HuiJiZhang）

> 一款完全离线、纯本机运行的个人记账 App（Android / Flutter）。
> 核心特色：微信 / 支付宝双通道自动记账——在本机读取支付完成页或支付通知，识别后弹窗确认并入账。

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Release](https://img.shields.io/github/v/release/18wake/huijizhang)](https://github.com/18wake/huijizhang/releases)
[![Platform](https://img.shields.io/badge/Platform-Android%207.0%2B-green)](https://github.com/18wake/huijizhang/releases)
[![Flutter](https://img.shields.io/badge/Flutter-3.35%2B-02569B)](https://flutter.dev)
[![SQLite](https://img.shields.io/badge/Storage-本地%20SQLite-orange)](docs/DATA_MODEL.md)

---

## 一、这个仓库交付了什么

| 交付物 | 位置 | 说明 |
| --- | --- | --- |
| 整体架构设计 | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | 分层架构、数据流、目录结构、模块规划、性能/隐私设计 |
| 核心数据模型 + 建表代码 | [docs/DATA_MODEL.md](docs/DATA_MODEL.md)、[assets/db/schema.sql](assets/db/schema.sql) | Transaction / AccountBook / PeriodicBill / SavingsPlan 四张表，含索引、外键、事务用法 |
| 本地数据层实现 | [lib/data/](lib/data) | `DatabaseHelper`（建表/升级/事务）、4 个模型、`TransactionRepository` 等仓储 |
| 主页账单列表 UI + 业务逻辑 | [lib/ui/home/](lib/ui/home)、[lib/state/home_controller.dart](lib/state/home_controller.dart) | 月度过滤、按日倒序分组、日小计/月汇总、空状态插画、FAB |
| 快速记账弹窗 | [lib/ui/quick_entry/quick_entry_sheet.dart](lib/ui/quick_entry/quick_entry_sheet.dart) | 数字键盘 + 分类网格，弹窗内完成记账，不跳页面 |
| 抽屉 / 设置 | [lib/ui/drawer/](lib/ui/drawer)、[lib/ui/settings/settings_page.dart](lib/ui/settings/settings_page.dart) | 钱迹风格侧边栏、暗黑模式、密码锁、CSV 备份、清空数据 |

## 🔒 隐私与数据安全

- **账目只存在本机**：SQLite 单文件 + SharedPreferences，无账号、无云端、无统计 SDK、无遥测；
- **自动记账在本机完成**：无障碍读到的页面文本、通知内容只在本地解析，诊断日志仅写入应用私有目录；
- **联网范围清晰**：账本数据保存在本地。联网仅用于可选的一言、更新日志，以及用户主动启用 AI 后访问自行配置的兼容接口；应用声明网络权限以支持这些功能；
- **AI 增强完全可选**：默认关闭；启用后由你自己填 OpenAI 兼容接口，仅把识别没把握的页面文本发给该端点，失败自动回退本地规则；
- 开源可审计：全部代码在仓库里，以上承诺都能对着源码验证。

## 🧰 功能总览

- **自动记账**：双通道捕获、支付页截图入账、三道去重、静默模式、页面语义闸门（待支付 / 广告 / 历史账单页不误触）
- **记账基础**：快速记账弹窗（数字键盘 + 分类网格）、自定义分类与 AI 图标、报销标记、分期、周期账单
- **资产管理**：多账本、钱包（余额 / 配色 / 图标）、预算（总预算 + 分类预算）、储蓄计划、总资产卡
- **报表与浏览**：月历视图、搜索、按日分组流水、日 / 月小计
- **数据安全**：CSV 导入导出、备份到本地 `/huiji` 目录、4 位密码锁（后台 60 秒重锁）
- **体验**：HyperOS / MIUI 风格 UI（flutter_miuix）、暗黑模式、双图标包、桌面快捷方式

## 💬 意见反馈

欢迎通过 [GitHub Issues](https://github.com/18wake/huijizhang/issues/new) 提交问题报告或功能建议。提交前可搜索现有 Issue，帮助减少重复反馈。请勿在公开 Issue 中填写账单截图、个人信息、API 密钥等敏感内容。

## 📥 下载安装

前往 [**Releases**](https://github.com/18wake/huijizhang/releases) 下载最新 `app-arm64-v8a-release.apk`
（arm64 单包，约 25 MB，Android 7.0+），覆盖安装即可升级，数据不受影响。

版本号规则：`v{主}.{次}.{当日迭代}.{月日}`，如 `v9.0.4.1110` = 11 月 10 日第 4 版。
更新内容见 [CHANGELOG.md](CHANGELOG.md)（App 内「关于页」也可查看）。

### 首次启动权限引导

App 首次启动会进入「开始页」，逐项引导开启以下权限——**每一项的作用都在页面上写明，可随时在系统设置中关闭**：

| 权限 | 用途 | 不开的后果 |
| --- | --- | --- |
| 无障碍 | 读取支付完成页文本（主通道） | 自动记账不可用 |
| 通知读取 | 读取支付类通知（兜底通道） | 支付页被屏蔽时可能漏记 |
| 悬浮窗 | 支付确认弹窗 | 只能静默入账，无法确认分类 |
| 电池无限制 / 自启动 | 服务保活 | 后台被杀后漏记 |
| 存储 | 备份导出 / 恢复 | 无法使用文件备份 |

## 🛠 从源码构建

环境要求为 Flutter 3.35+、JDK 17 和 Android SDK。仓库已包含 Android 工程，无需重新生成平台壳。

```bash
flutter pub get
flutter run
flutter build apk --release --target-platform android-arm64
```

构建仅生成 `arm64-v8a` 安装包，产物位于 `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`。
项目不再构建 `armeabi-v7a`、`x86_64` 或通用 APK。代码检查使用 `flutter analyze`，测试使用 `flutter test`。

## 项目结构与技术栈

**核心（本次已实现 UI 与业务逻辑）**

- ✅ 主页：顶部栏（汉堡菜单 / 月份选择器 / 日历 / 统计 / 扫码占位）
- ✅ 月度汇总头：当月总支出、总收入大字展示
- ✅ 账单流水：按日期**倒序**分组（今天 / 昨天 / 10 月 14 日），每天标题右侧显示当日支出/收入小计
- ✅ 空状态：北极熊坐在冰块上钓鱼的手绘风插画（纯 `CustomPainter`，零图片资源）
- ✅ 底部大号蓝色 FAB → 快速记账弹窗（支出/收入/转账 + 分类网格 + 数字键盘 + 备注）
- ✅ 分类支持**自定义**：分类网格末尾「自定义」可添加自己的分类名（本地保存）
- ✅ 金额配色：支出 `-¥` **绿色**、收入 `+¥` **红色**（按产品要求）
- ✅ 点击账单 → 详情弹窗（编辑 / 删除 / 标记可报销 / 标记已报销）
- ✅ 顶部月份 → 滚轮日期选择器，切换后列表与统计即时刷新
- ✅ **日历账本**（右上角日历图标进入）：白色圆角日历卡片 + 农历/节气 + 当日结余联动（绿+/红-）+ 收&支/结余/收入/支出统计面板 + 记账/「今」双悬浮按钮
- ✅ 侧边栏：应用标题 + 七项菜单
- ✅ 设置：暗黑模式、密码锁、导出 CSV 备份、清除本地数据

**二期（本次已实现 UI 与业务逻辑，接入侧边栏菜单）**

- ✅ **我的账本**（多账本）：账本卡片列表、新建 / 重命名 / 归档 / 删除、点击切换当前账本
  （「当前账本」= 默认账本，记一笔、主页过滤、抽屉显示三处永远一致；删除当前账本自动回落到剩余账本）
- ✅ **搜索账单**：关键词防抖搜索 + 类型（全部/支出/收入/转账）+ 时间（全部/本月/近三月/今年）筛选，
  汇总行「共 N 笔 · 支出 ¥X · 收入 ¥Y」，结果按日分组展示
- ✅ **报销管理**：可报销 / 已报销账单清单，全部 / 待报销 / 已报销三档筛选 + 金额汇总卡
- ✅ **分期 · 周期**：周期计划管理（每天/每周/每月/每年 + 间隔 + 锚点日 + 截止日期 + 分期），
  **到期生成器**在 App 启动时本地校验 `next_run_date` 批量落库（单计划一次最多补 24 期，
  账单写入与顺延在同一事务里完成），支持手动立即生成本期、编辑 / 结束 / 恢复 / 删除
- ✅ **存钱计划**：进度条 + 已存/目标/还差展示，存一笔累计入账（存满自动标记达成），
  灵活存钱 / 固定月存两种计划类型，编辑 / 终止 / 恢复 / 删除

**通知自动记账（Android）**

- ✅ **通知监听自动记账**：`NotificationListenerService` 捕获支付类通知（金额 + 支付关键词双命中才入队，
  聊天等无关通知直接忽略）→ 暂存本地队列 → 解析金额 / 收支方向 / 分类 / 商户 → 自动落库为账单。
  **实时入账**：捕获后经 MethodChannel 即时落库并刷新今日账单，App 回前台也会自动同步，
  无须手动「立即同步」（保留该入口用于补记与查看新增笔数）
- ✅ **尽量记录**：金额能识别就入账，首次出现直接记录无需确认（备注不再标「待确认」）；
  方向无法确定时默认记为支出。金额识别自动跳过「余额 / 结余 / 剩余 / 可用」紧邻的干扰
  数字（如「可用余额支付30元」正确取 30）；方向词覆盖 免密支付 / 代扣 / 扣费 / 代付 / 代缴 / 结息 等
- ✅ **悬浮窗确认（SYSTEM_ALERT_WINDOW）**：支付通知到达时弹出**居中卡片式弹窗**，
  分类分「支出 4 列 × 3 排 / 收入 3 列 × 2 排」两档切换，一点即记（方向随分类）；
  5 分钟内出现同金额重复支付时弹窗提示确认，「再记一笔」才重复入账、「跳过」则不入账。
  未授予悬浮窗权限时自动按解析结果入账
- ✅ **防漏防重**：①已处理通知 id 幂等键（同一通知重放不重复入账）；②语义去重（5 分钟内同金额同方向只
  记一次，App 推送 + 银行短信双通知不重复）；③通知队列加锁 + 同步提交，取队与入队无竞态
- ✅ **设置页「自动记账」段**：总开关（关闭即丢弃暂存通知）、通知读取权限与悬浮窗权限状态 + 「去授权」、
  手动「立即同步」（显示上次同步时间与新增笔数）、「跳过记录」查看未入账通知（解析失败 / 重复原因）
- ✅ **常驻服务通知**：授权后显示常驻通知「汇记账自动记账」（服务运行中 · 已捕获 N 条支付通知），
  后台保活 + 用户随时可见服务状态；服务失联时文案变为「服务未连接 · 打开汇记账可自动修复」
- ✅ **0.5.1 可靠性自愈**：①打开 App 自动自检——覆盖安装 / 系统回收后监听服务失联时
  自动请求系统重新绑定（`requestRebind`）并补发常驻通知；②设置页显示服务连接状态，
  失联时一键「修复」；③通知渠道任何发通知路径都会先创建（渠道缺失通知会被系统静默丢弃）；
  ④监听服务所有回调 `catch(Throwable)` 兜底——进程崩溃会被系统解绑监听（表现为
  「收不到支付通知 + 常驻通知消失」），现在任何异常都只降级不崩溃；⑤金额识别放宽：
  「金额：30.00」「30.00」两位小数等写法也能命中粗筛；⑥release 包显式关闭 R8 混淆/资源收缩
  （AGP 9 起默认开启），排除混淆破坏系统回调路径的风险
- ✅ **0.5.2 体验优化**：①悬浮窗改版——居中卡片弹窗 + 两档分类网格，**30 秒超时且触摸即重置
  倒计时**（选择中绝不自动消失），多条支付通知**排队逐条展示**不再互相顶掉；②**诊断日志**——
  设置 → 自动记账 → 诊断日志，记录「通知捕获 / 粗筛过滤 / 弹窗展示与决策 / 解析入账」全链路，
  支持复制 / 清空，用于排查漏记与弹窗问题；③服务健康检测改为「常驻通知存活 + 心跳」双重判断，
  进入设置页即刷新状态（不再误报 / 不再找不到修复按钮）；④一键发布自动化（见「六、开源与发版」）
- ✅ **0.7.0 彩色图标与一言焕新**：①全 App 彩色图标（Fluent Emoji Flat 开源库，离线 SVG 渲染）；
  ②自定义分类可从 70+ 图标的备用图库自选图片；③侧边栏白色主题、菜单下移，标题下接入
  开源「一言」短语（hitokoto.cn）；④首页月份位置 5 秒后显示一言（与侧边栏同句），
  点击恢复月份并可选择，5 秒无操作再回语句；⑤右上角扫码（OCR）入口隐藏
- ✅ 解析规则全部在 Dart 端（`NotificationParser`），微信付款 / 支付宝支付成功 / 银行短信 /
  转账 / 提现 / 还款 / 工资 / 红包等场景均有测试覆盖
- ✅ 包名与版本：Android `com.huijizhang.huiwanji`（versionName 7.0.1019，versionCode 701019），
  iOS `com.huijizhang.huiwanji`，应用名「汇记账」

## 目录结构

```
qianji_local/
├── pubspec.yaml
├── assets/db/schema.sql          # 核心建表代码（唯一数据源）
├── docs/
│   ├── ARCHITECTURE.md           # 整体架构设计
│   └── DATA_MODEL.md             # 数据模型详解
└── lib/
    ├── main.dart                 # 启动：初始化本地库 → runApp
    ├── app.dart                  # Provider 装配 + 主题切换
    ├── core/
    │   ├── constants/categories.dart   # 分类（图标 key / 名称 / 类型）
    │   ├── theme/app_theme.dart        # 明暗两套主题
    │   └── utils/formatters.dart       # 金额 / 日期 / 日期分组文案
    ├── data/
    │   ├── db/database_helper.dart     # 建表、升级、事务、清库
    │   ├── models/                     # transaction / account_book / periodic_bill / savings_plan
    │   ├── repositories/               # 事务化读写 + 月度查询 + 搜索 + 统计
    │   └── services/
    │       ├── backup_service.dart     # 本地 CSV 导出
    │       ├── notification_parser.dart# ★ 支付通知解析（金额/方向/分类/商户）
    │       └── auto_record_service.dart# ★ 自动记账桥接（通知队列 → 解析 → 落库）
    ├── state/
    │   ├── home_controller.dart        # ★ 主页业务逻辑（分组/汇总/排序/账本过滤）
    │   ├── books_controller.dart       # ★ 账本切换（当前账本 = 默认账本）
    │   ├── auto_record_controller.dart # ★ 自动记账开关 / 授权状态 / 手动同步
    │   └── settings_controller.dart    # 暗黑模式、密码锁
    └── ui/
        ├── home/                       # ★ 主页：顶部栏 / 汇总 / 流水列表 / 空状态
        ├── quick_entry/                # ★ 记一笔弹窗（数字键盘 + 分类网格）
        ├── transaction/                # 账单详情、统计弹窗
        ├── books/                      # ★ 我的账本（多账本管理）
        ├── search/                     # ★ 搜索账单
        ├── reimburse/                  # ★ 报销管理
        ├── periodic/                   # ★ 分期 · 周期（到期生成器）
        ├── savings/                    # ★ 存钱计划
        ├── drawer/                     # 侧边栏菜单
        ├── settings/                   # 设置·关于
        └── common/                     # 占位页等通用组件
```

## 运行与测试

### 5.1 环境准备（Windows）

> **本机已自动完成**：Flutter 3.47.7（stable / Dart 3.13.5）安装于 `D:\flutter`，
> `D:\flutter\bin` 已加入用户 PATH，国内镜像已写入用户环境变量
> （`PUB_HOSTED_URL=https://pub.flutter-io.cn`、
> `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`）。
> **新开一个终端**即可直接使用 `flutter` 命令。

```powershell
# 自检（可选）
flutter doctor
```

> 跑 **Android 真机**还需要：手机开启「开发者选项 + USB 调试」，或安装 Android Studio
> （含 Android SDK + 模拟器）。只跑 **单元/集成测试**不需要任何设备。

### 5.2 运行 App

本仓库已含 `android/`、`ios/` 平台壳（Android 包名 `com.huijizhang.huiwanji`，versionName 7.0.1019 / versionCode 701019；iOS Bundle ID `com.huijizhang.huiwanji`），直接运行：

```powershell
cd <本仓库>
flutter pub get

# 连接真机或启动模拟器后
flutter run
```

若要重新生成平台壳：`flutter create . --platforms android,ios --org com.huijizhang`。

**打包安装到手机（release，无需签名配置）**：

```powershell
flutter build apk --release --target-platform android-arm64  # 仅构建 arm64-v8a
```

产物为 `build\\app\\outputs\\flutter-apk\\app-arm64-v8a-release.apk`；
首次安装需在手机上允许「安装未知来源应用」。

### 5.3 自动化测试（不需要设备）

```powershell
flutter analyze     # 静态检查 → 期望输出 "No issues found!"
flutter test        # 63 个测试：13 逻辑 + 16 数据库集成（真实 SQLite）+ 34 自动记账（22 解析 + 12 落库/防重/悬浮窗）
```

- `test/logic_test.dart`：金额/日期格式化、主页按日倒序分组与小计、周期顺延、
  存钱进度、模型往返、分类映射。
- `test/db_test.dart`（基于 `sqflite_common_ffi` 内存库）：`schema.sql` 建表 + 默认账本初始化、
  月度半开区间查询与倒序、软删除语义、报销打标持久化、搜索过滤、外键约束。
- `test/phase2_db_test.dart`（每用例独立内存库）：周期账单到期生成器（逐期生成顺延 /
  分期还清自动结束 / 截止日期截断 / 24 期补账上限 / 手动生成单期）、存钱累计与自动达成、
  账本管理（新建 / 切换 / 重命名 / 删除回落）、报销状态搜索、默认账本唯一性。

### 5.4 手工验收清单（对照需求逐条点一遍）

| # | 操作 | 预期结果 |
| --- | --- | --- |
| 1 | 打开 App | 直接进入主页：顶部栏 + 月度汇总 + 当月流水（或空状态），无任何登录/联网提示 |
| 2 | 无数据时 | 浅蓝灰底「北极熊坐冰块钓鱼」插画 +「本月还没有账单哦」+ 切换月份说明文案 |
| 3 | 点 FAB「+」 | 弹出记账弹窗：支出/收入/转账切换、分类网格、数字键盘、备注框，不跳页 |
| 4 | 输金额 30 → 选「餐饮」→「记一笔」 | 弹窗关闭，列表出现该笔，日分组头与月度汇总同步更新 |
| 5 | 再记一笔收入 100 | 金额显示 `+¥100.00` **红色**；支出显示 `-¥xx` **绿色** |
| 6 | 列表顺序 | 按日期倒序（今天 → 昨天 → 10月14日），每天标题右侧显示当日 `支/收` 小计 |
| 7 | 点月份 `2026-10` | 弹出**年/月/日 三列滚轮**日期选择器（平面化滚轮，上下滑动字体不变形，边缘渐变淡出；「今天 / 确定」按钮）；确认后切换到所选月份，按钮仍显示年月 |
| 8 | 点右上角日历图标 | 进入**日历账本页**：自定义星期栏（一~日）、日期下显示农历/节气、有账单的日期显示日总结余（+红 / -绿）、选中日期浅蓝高亮；下方「收&支/收入/支出」Tab 过滤当日账单（「收&支」额外显示月度小字与日期下的日总结余）；底部蓝色「+」记账、白色「今」回今天 |
| 9 | 点一条账单 | 详情弹窗：编辑 / 删除（二次确认）/ 可报销→已报销→取消报销 循环打标 |
| 10 | 编辑账单 | 复用记账弹窗并回填原值，保存后列表刷新 |
| 11 | 汉堡菜单 | 抽屉：应用标题 + 七项菜单 |
| 12 | 设置·关于 | 暗黑模式即时生效；密码锁可设 4 位密码；导出 CSV 生成到文档目录；清除数据后列表清空并保留「日常账本」 |
| 13 | 抽屉「我的账本」 | 账本卡片列表（当前账本绿标「使用中」）；新建 / 重命名 / 归档 / 删除；点其他账本卡片切换，主页流水随账本过滤 |
| 14 | 抽屉「搜索账单」 | 输入关键词（350ms 防抖）+ 类型/时间筛选；汇总行「共 N 笔 · 支出 · 收入」；点结果进详情弹窗 |
| 15 | 抽屉「报销管理」 | 顶部三档筛选（全部/待报销/已报销）+ 两汇总卡；账单详情里打「可报销」标后出现在此 |
| 16 | 抽屉「分期·周期」 | 新建周期计划（如每月房租）；顶部「同步」或 App 重启后到期自动生成账单；点卡片可立即生成本期/编辑/结束/删除 |
| 17 | 抽屉「存钱计划」 | 新建计划（灵活/固定月存）→ 存一笔 → 进度条增长，存满自动「已达成 🎉」 |
| 18 | 设置 → 自动记账 →「去授权」 | 跳系统「通知读取权限」页，开启「汇记账自动记账」返回后状态变「已授权 · 服务运行中」；出现常驻通知「汇记账自动记账 · 服务运行中」；若显示「服务未连接」点「修复」即可重连（0.5.1 自愈）；「悬浮窗权限」同页授权后弹窗可用 |
| 19 | 授权后用微信/支付宝付款 | 支付通知到达即弹**居中卡片悬浮窗**选消费用途（支出 4 列 × 3 排 / 收入 3 列 × 2 排，一点即记；不选 30 秒默认按识别分类入账，**触摸弹窗即重置倒计时**；多条通知排队逐条展示），账单**实时**出现在今日流水（金额/收支/分类/商户·来源备注），无须手动同步；同一付款的双通知只记一笔；5 分钟内同金额再支付会弹窗提示「再记一笔 / 跳过」 |
| 20 | 关闭「通知自动记账」开关 | 之后收到的支付通知不再入账（也无弹窗），暂存通知被丢弃 |
| 21 | 设置 → 自动记账 →「跳过记录」 | 可查看未入账的通知及原因（无法解析金额 / 重复通知 / 重复账单），支持清空；非支付类通知直接忽略，不进此列表 |
| 22 | 设置 → 自动记账 →「诊断日志」 | 查看「通知捕获 / 粗筛过滤 / 弹窗展示与决策 / 解析入账」全链路日志，可一键复制 / 清空；漏记、弹窗异常都能在这里找到原因 |

### 5.5 常见问题

- **`flutter pub get` 慢/失败**：确认两个镜像环境变量已写入并**重开终端**再试。
- **`flutter run` 找不到设备**：`flutter devices` 查看；Android 需开 USB 调试并允许调试授权。
- **只想在 Windows 电脑上跑界面**：sqflite 官方支持 Android/iOS/macOS；Windows 桌面需额外加
  `sqflite_common_ffi`（+ `sqlite3_flutter_libs`）并在 `DatabaseHelper` 切换到 ffi 工厂，
  `flutter run -d windows` 即可；改动约 10 行，见 ARCHITECTURE.md。

---

## 开源与发版

**仓库**：[github.com/18wake/huijizhang](https://github.com/18wake/huijizhang) · 开源协议 MIT（[LICENSE](LICENSE)）·
更新记录见 [CHANGELOG.md](CHANGELOG.md)；安装包发布在
[Releases](https://github.com/18wake/huijizhang/releases)（只发布 arm64 单包）。

### 一键发版

**只构建 arm64 单包**（不再产出 armeabi-v7a / x86_64 与通用 fat 包）：

```bash
python tool/build_apk.py
```

自动完成：自愈设置页引用 → 源码校验 → `flutter build apk --release --target-platform
android-arm64` → 产物校验（架构 / 图标 / 设置入口）→ **替换桌面安装包**
`汇记账_v<版本>_手机版.apk` 与 `app-arm64-v8a-release.apk`。

**发布到 GitHub**：

```bash
python tool/publish_github.py
```

同步 CHANGELOG 到仓库与公开 Pages（App 的在线日志源）、创建 `v<版本>`
**Release** 并上传安装包（Release 说明取自 CHANGELOG 对应版本段落）。
凭据复用 Windows 凭据管理器中 github.com 的令牌，脚本不保存令牌；
github.com 直连不通时全程走 `api.github.com`。


**版本号约定**：显示版本为 `v{主}.{次}.{当日迭代}.{MMDD}`（如 `v8.0.0.1023`），末位是当日日期（月日）；
同一天多次迭代时，日期前的迭代号自动 +1（`v8.0.1.1023`），跨日归零。`build_release.bat` 构建前会调用
`scripts/version_bump.js` 自动递增并同步 `pubspec.yaml`（三段版本 + versionCode=YYMMDDNN）与设置页显示版本。
只换桌面包不发版：`node scripts/release.js --desktop-only`。凭据复用 Windows 凭据管理器中
github.com 的令牌（`git credential fill`），脚本不保存任何令牌。

> 注意：若令牌没有 `workflow` 权限，`.github/workflows/` 暂不入库（GitHub 会拒绝含工作流
> 文件的提交）；补上该权限后执行 `git add .github && git commit -m ci && git push` 即可启用。

### 6.2 CI 自动发版（可选）

`.github/workflows/release.yml`：推送 `v*` 形式的 tag 后，GitHub Actions 自动构建三架构
APK 并创建 Release（Release 说明同样取自 CHANGELOG）。正式对外发版时执行：

```bash
git tag v0.5.2 && git push origin v0.5.2
```

