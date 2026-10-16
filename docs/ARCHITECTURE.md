# 钱迹（本地版）· 整体架构设计

> 目标：一款 **完全离线、纯本地运行** 的个人记账 App。无云端服务、无服务器接口、无账号系统，
> 所有读写只发生在本机 SQLite 与本机文件中。

---

## 1. 设计原则

| 原则 | 落地方式 |
| --- | --- |
| **本地优先，数据不出机** | 数据全部存本机 SQLite，备份走本地文件；当前版本不含账号 / 云同步（暂无服务器），具备联网能力、后续可安全扩展；不采集埋点 |
| **数据只属于用户** | 无账号、无埋点、无远程配置；导出 CSV 由用户自己保管；「清除本地数据」一键物理删除 |
| **写入必须可靠** | 所有写操作经过 Repository，并在 `Transaction`（数据库事务）中完成；软删除 + 外键约束保证一致性 |
| **主页即账本** | 打开 App 直接看到「最近花费」流水，记一笔 ≤ 3 次点击（FAB → 输金额 → 保存） |
| **可演进** | 分层清晰、表结构带版本迁移策略，二期功能（账本/报销/分期/存钱）只加模块不动主页 |

## 2. 技术选型

| 关注点 | 选择 | 理由 |
| --- | --- | --- |
| 跨端 UI | **Flutter 3.x（Dart 3）** | 一套代码 Android / iOS；自绘能力强，滚轮选择器、抽屉、弹窗键盘都能高保真还原 |
| 本地存储 | **SQLite（sqflite）** | 文件型单机库，支持事务、索引、外键；天然满足「本地事务处理」 |
| 状态管理 | **Provider + ChangeNotifier** | 主页单向数据流足够；无样板代码，易测试 |
| 本地配置 | **shared_preferences** | 暗黑模式、密码锁开关等轻量键值 |
| 图标 / 插画 | **IconData + CustomPainter** | 空状态北极熊、抽屉头像均为矢量绘制，零图片资源、包体小、可随主题变色 |
| 导出 | **本地 CSV 文件** | 不接分享 SDK 也能落到 App 文档目录；后续可加 `xlsx` 导出 |

## 3. 分层架构

```
┌────────────────────────── Presentation：Flutter Widgets ─────────────────────────┐
│  HomePage                                                                      │
│  ├─ HomeTopBar（汉堡菜单/月份选择/日历/统计/扫码）                                 │
│  ├─ MonthSummaryHeader（月总支出 / 月总收入）                                     │
│  ├─ BillList → DayGroupHeader + BillTile（按日倒序分组流水）                       │
│  ├─ EmptyBillsView + PolarBearPainter（空状态插画）                               │
│  └─ QuickEntryFab（底部大号蓝色 +）                                              │
│  QuickEntrySheet（数字键盘+分类网格）· TransactionDetailSheet · MonthlyStatsSheet │
│  AppDrawer · SettingsPage · FeaturePlaceholderPage                              │
└───────────────▲─────────────────────────────────────────────┬───────────────────┘
                │ context.watch / Consumer 重建               │ showXxxSheet / push
┌───────────────┴─────────────────────────────────────────────▼───────────────────┐
│  State：ChangeNotifier                                                         │
│  HomeController（月度加载 · 按日分组 · 汇总统计 · 增删改编排）                       │
│  SettingsController（暗黑模式 · 密码锁）                                          │
└───────────────▲─────────────────────────────────────────────┬───────────────────┘
                │ Future<T>                                     │
┌───────────────┴─────────────────────────────────────────────▼───────────────────┐
│  Repository：事务化数据访问                                                      │
│  TransactionRepository（月度查询/搜索/统计/软删除/批量写）                          │
│  AccountBookRepository（多账本 CRUD）· BackupService（CSV 导出）                  │
└───────────────▲─────────────────────────────────────────────┬───────────────────┘
                │                                               │
┌───────────────┴─────────────────────────────────────────────▼───────────────────┐
│  Data：DatabaseHelper + SQLite（qianji_local.db）                                │
│  · 打开/建表/版本升级 · PRAGMA foreign_keys=ON · clearAllData（事务清库）          │
│  · SharedPreferences（设置） · 应用文档目录（导出文件）                            │
└──────────────────────────────────────────────────────────────────────────────────┘
```

**依赖方向严格自上而下**：Widget 不直接碰 SQL，Repository 不认识 Widget，
`HomeController` 是主页唯一的"业务大脑"。这样主页逻辑（分组、汇总）可以脱离 UI 单测。

## 4. 目录结构

```
lib/
├── main.dart                     # 启动：初始化 DB / Settings → runApp
├── app.dart                      # MultiProvider 装配 + MaterialApp 明暗主题
├── core/
│   ├── constants/categories.dart # TxType、CategoryDef、AppCategories（图标 key ↔ IconData）
│   ├── theme/app_theme.dart      # ColorScheme.fromSeed 明暗两套
│   └── utils/formatters.dart     # Fmt：金额千分位、月份、日期分组文案、HH:mm
├── data/
│   ├── db/database_helper.dart   # 单例；执行 assets/db/schema.sql；升级；清库
│   ├── models/
│   │   ├── transaction.dart      # 账单（表 transactions）
│   │   ├── account_book.dart     # 账本
│   │   ├── periodic_bill.dart    # 周期/分期账单
│   │   └── savings_plan.dart     # 存钱计划
│   ├── repositories/
│   │   ├── transaction_repository.dart
│   │   └── account_book_repository.dart
│   └── services/backup_service.dart
├── state/
│   ├── home_controller.dart      # ★ 主页业务逻辑
│   └── settings_controller.dart
└── ui/
    ├── home/
    │   ├── home_page.dart
    │   └── widgets/{home_top_bar, month_summary_header, bill_list, bill_tile,
    │               day_group_header, empty_bills_view, polar_bear_painter,
    │               month_wheel_picker}.dart
    ├── quick_entry/quick_entry_sheet.dart
    ├── transaction/{transaction_detail_sheet, monthly_stats_sheet}.dart
    ├── drawer/{app_drawer, masked_avatar_painter}.dart
    ├── settings/settings_page.dart
    └── common/feature_placeholder.dart
```

## 5. 关键数据流

### 5.1 主页加载（默认展示当前月份）

```
HomePage.initState(等价于 Provider create)
  → HomeController.loadMonth(DateTime.now())
      1. month 归一到当月 1 号 00:00
      2. TransactionRepository.byMonth(month, bookId)
           SQL: SELECT * FROM transactions
                WHERE bill_time >= ? AND bill_time < ?   -- 半开区间，命中索引
                  AND account_book_id = ? AND deleted_at IS NULL
                ORDER BY bill_time DESC, id DESC         -- 最近花费永远在最上面
      3. groupByDay(rows)：按 yyyy-MM-dd 聚合 → DaySection{day, label, items, expense, income}
      4. 月度汇总 monthExpense / monthIncome 顺手累计（一次查询，零额外 IO）
  → notifyListeners() → BillList 重建
```

### 5.2 记一笔（弹窗内完成，不跳页面）

```
FAB(onPressed) → showQuickEntrySheet()
  用户：选类型(支出/收入/转账) → 点分类 → 数字键盘输金额 → 可选备注 → 「记一笔」
  → HomeController.saveTransaction(tx, editing: null)
      → TransactionRepository.insert(tx)   （单条写入天然原子）
      → loadMonth(currentMonth)            （列表 + 汇总一起刷新）
  → 弹窗自动关闭
```

### 5.3 删除 / 报销标记（事务保证一致性）

```
BillTile.onTap → TransactionDetailSheet
  「删除」→ 二次确认 → HomeController.removeTransaction
        → TransactionRepository.softDelete(id)
             db.transaction((txn) async {
               txn.update(..., {'deleted_at': now, 'updated_at': now}, where:'id = ?');
               // 未来联动（如退回存钱计划额度）也在这同一个事务里，要么全成、要么全不成
             })
  「标记可报销 / 已报销」→ setReimburseStatus(id, status)（报销管理模块的数据来源）
```

## 6. 主页业务逻辑设计（`HomeController`）

| 能力 | 实现要点 |
| --- | --- |
| 月份切换 | `month` 一律归一为当月 1 号；上/下月、滚轮选择器统一走 `loadMonth(DateTime)` |
| 倒序分组 | 数据源已 `ORDER BY bill_time DESC`；`groupByDay` 用**有序 Map** 保序聚合，天然"最近在最上" |
| 日期分组文案 | `today` → `今天`；`today-1` → `昨天`；同年 → `10月14日`；跨年 → `2025年12月3日` |
| 日小计 | 分组时顺手累计 `expense / income`，转账不计入收支 |
| 月汇总 | `monthExpense / monthIncome / monthBalance / monthCount`，来自同一次查询结果 |
| 空态判断 | `sections.isEmpty && !isLoading` → 空状态插画页 |
| 统计排行 | `topCategories()` 按分类聚合支出，供统计弹窗画条形图 |
| 异常处理 | 查询失败捕获后写入 `errorMessage`，主页显示重试按钮，不会白屏 |

复杂度：一次月度查询 O(n log n)（由索引承担排序），分组聚合 O(n)，n 为当月账单数（典型 < 1000）。

## 7. 交互规范（对齐钱迹原版）

1. **月份选择**：点顶部月份文字（或日历页顶部日期）→ 弹出「年 / 月 / 日」三列滚轮选择器（平面化滚轮 + 上下渐变淡出，边缘字体不变形；今天 / 确定按钮）→ 确定后切换月份（日历页跳到该日）；入口按钮始终只显示年月。
2. **记一笔**：底部正中大号蓝色圆形 FAB，柔和阴影；弹窗内"分类网格 + 数字键盘"，全程不跳页。
3. **账单项**：左=灰色系分类图标；中=分类名称 + 备注；右=金额（支出 `-¥` **绿**，收入 `+¥` **红**，按产品要求）。
4. **日分组头**：左侧 `今天 / 昨天 / 10月14日`，右侧当日 `支 ¥xx`、`收 ¥xx` 小计（为 0 的不显示）。
5. **空状态**：淡蓝灰底 + 北极熊坐冰块钓鱼手绘插画，主标题"本月还没有账单哦"，副标题解释月份切换。
6. **抽屉**：本地版不做账号体系（头像 / 用户名 / VIP / 使用天数等已移除），仅应用标题 + 七项菜单（灰色线框图标）。

## 8. 模块规划与实现状态

| 模块 | 状态 | 说明 |
| --- | --- | --- |
| 主页账单流水 | ✅ 完整 | UI + 业务逻辑 + 空态 + FAB |
| 记一笔 | ✅ 完整 | 弹窗键盘 + 分类网格 + 三种类型 |
| 我的账本（多账本） | 🟡 数据层就绪 | `account_books` 表 + `AccountBookRepository`；UI 为二期（选账本、账本切换过滤主页） |
| 报销管理 | 🟡 数据层就绪 | `reimburse_status`（0 不可报销 / 1 可报销 / 2 已报销）已在详情弹窗可打标；列表筛选页二期 |
| 搜索账单 | 🟡 数据层就绪 | `TransactionRepository.search()` 支持关键词 + 时间段 + 类型 + 账本组合条件 |
| 分期·周期 | 🟡 数据层就绪 | `periodic_bill` 表含频率/间隔/锚点日/下次执行/分期期数；生成账单走批量事务 `insertMany` |
| 存钱计划 | 🟡 数据层就绪 | `savings_plan` 表含目标额/已存/截止日；进度条 UI 二期 |
| 设置·关于 | ✅ 完整 | 暗黑模式、密码锁、CSV 备份、清除本地数据 |
| 统计图表 | 🟢 雏形 | 月度收支 + 分类排行弹窗；趋势图二期 |
| 日历账本 | ✅ 完整 | 右上角日历图标进入：`table_calendar` + `lunar`（农历/节气）+ 当日结余联动 + 月度统计面板；记一笔复用快速记账弹窗，删除走软删除并同步主页 |

## 9. 性能与体验

- **索引**：`bill_time`、`(account_book_id, bill_time)`、`(account_book_id, type, bill_time)` 等（见 schema.sql），
  月度查询与排序不走全表扫描。
- **一次查询多处使用**：列表、日小计、月汇总、分类排行全部来自同一批内存数据。
- **软删除**：`deleted_at` 而非 `DELETE`，避免误删不可恢复；查询统一过滤 `deleted_at IS NULL`。
- **重建最小化**：状态集中在 `HomeController`，Widget 尽量 `const`；列表用 `ListView.builder` 惰性构建。
- **插画零资源**：`CustomPainter` 绘制，无 PNG 解码开销，支持明暗主题换色。
- **下拉刷新**：`RefreshIndicator` 包裹列表（含空态），任何状态都可刷新。

## 10. 隐私与安全

1. **无网络能力**：`pubspec.yaml` 无网络依赖；发布包从 `AndroidManifest.xml` 移除
   `<uses-permission android:name="android.permission.INTERNET"/>`（调试期需保留，用于热重载通道）。
2. **无账号**：不存在注册/登录/上传，任何数据不会离开设备。
3. **密码锁**：`SettingsController` 保存开关与 PIN（本地），启动/回前台校验（二期可加 `local_auth` 生物识别）。
4. **备份即文件**：CSV 导出到应用文档目录（`qianji_YYYYMMDD.csv`），用户自行拷走；App 不代传。
5. **清除数据**：`DatabaseHelper.clearAllData()` 在一个事务里清空 4 张表，物理删除、不可恢复（符合"本地数据清除"预期）。

## 11. 测试建议（后续）

- 纯逻辑单测：`Fmt.money / Fmt.dayLabel`、`HomeController.groupByDay`（跨月、跨年、同日多笔、转账不计收支）。
- 仓储集成测试：`sqflite_common_ffi` 起内存库，验证月度区间查询、软删除过滤、`insertMany` 事务回滚。
- Widget 测试：空态渲染、日分组头小计、FAB 弹窗保存后列表刷新。

## 12. 路线图

1. 二期：账本管理 UI、搜索页、报销清单、存钱计划进度页。
2. 二期：周期账单到期生成器（本地定时校验 `next_run_date`，`insertMany` 批量落库）。
3. 三期：趋势图表（月度折线/年历热力图）、XLSX 导出、指纹解锁、桌面小组件（今日支出）。
