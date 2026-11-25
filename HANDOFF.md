# HANDOFF · 汇记账交接文档

> 给下一个接手 Agent 的完整上下文。读完这一份即可继续开发，不需要翻聊天记录。
> 最后更新：2026-11-05 · 当前显示版本 **v9.0.6.1104**（pubspec `9.0.0+26110406`）· DB v6
> 本地 HEAD `f7f1873` = GitHub main = 最近一次 Release **v8.0.1.1029**（10-29）
> 11-03 起的全部工作（预算、UI 革新、识别扩充等）**已打包到桌面、未推 GitHub Release**。

---

## 0. 红线（先读这个）

1. **第三方 App 的分析产物绝不入仓**。本仓库是公开 GitHub 仓库（`18wake/huijizhang`）。
   对任何第三方商业应用做功能调研时，分析工件（dump / 摘要 / 报告）一律放仓库外
   （如 `%TEMP%\rea_shark`）；仓库内注释与文档**不得出现任何第三方应用名或分析字样**
   ——用户曾因此要求做过一次全仓清理 + git 历史重写强推，勿重蹈。
2. **release.js 会推 GitHub + 发 Release**，属于对外发布动作，必须用户明确要求才能执行。
   只打包到桌面 ≠ 发版；`version_bump.js` + `flutter build apk` + 拷贝桌面是常规迭代。
3. 发布前 CHANGELOG.md 必须先写好对应版本条目（release notes 直接取自该文件）。
4. **pubspec.lock 不要乱动**：`flutter pub get` 时若没带
   `PUB_HOSTED_URL=https://pub.flutter-io.cn`，锁文件会被改写到 pub.dev 并可能升版本。
   误改后 `git checkout -- pubspec.lock` 再用镜像源重新 `flutter pub get`。

## 1. 项目概况

**汇记账**：完全离线、纯本地的个人记账 App。

| 项 | 值 |
|---|---|
| 技术栈 | Flutter 3.x（Dart 3）+ Android 原生 Kotlin（无障碍/通知/悬浮窗/截图） |
| 状态管理 | Provider + ChangeNotifier |
| 存储 | SQLite（sqflite），schema 唯一数据源 `assets/db/schema.sql`（当前 v6） |
| UI 组件库 | `flutter_miuix`（HyperOS 风格）+ 自研 `hero_kit` 设计系统（见 §5.4） |
| 包名 | `com.huijizhang.huiwanji` |
| 仓库 | 公开 GitHub `18wake/huijizhang` |
| 核心卖点 | 无障碍自动记账（支付完成页抓取）、AI 精析/图标、预算、多账本 |

模块状态：主页流水 ✅ · 记一笔 ✅ · 日历 ✅ · 预算 ✅ · 报销 ✅ · 存钱 ✅ · 周期/账本数据层就绪 ·
无障碍自动记账 ✅ · AI 增强 ✅ · 多账本 UI ✅。

## 2. 环境与构建发版

| 项 | 值 |
|---|---|
| Flutter / JDK / Android SDK | `D:\flutter` / `D:\jdk17` / `D:\android-sdk` |
| 国内镜像（**pub get 必带**） | `PUB_HOSTED_URL=https://pub.flutter-io.cn`、`FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn` |
| 构建 | **仅构建 `arm64-v8a`**：`flutter build apk --release --target-platform android-arm64`（禁止产出 `armeabi-v7a`、`x86_64` 和通用包；R8/资源收缩**已关闭**，为保护无障碍/通知系统回调，勿开） |
| 桌面 APK | arm64 包复制到桌面：`汇记账_v{显示版本}_手机版.apk` + `app-arm64-v8a-release.apk` |
| GitHub 直连 | 时通时断；失败可重试或走 `scripts/release.js` 的 API 备用通道 |

**Agent 执行环境坑**：本机 shell 可能被剥离 `LOCALAPPDATA` / `APPDATA` / `ProgramFiles(x86)`。
跑 `flutter analyze / test / build` 前先补：

```powershell
[Environment]::SetEnvironmentVariable('APPDATA','C:\Users\langwei\AppData\Roaming','Process')
[Environment]::SetEnvironmentVariable('LOCALAPPDATA','C:\Users\langwei\AppData\Local','Process')
[Environment]::SetEnvironmentVariable('ProgramFiles','C:\Program Files','Process')
[Environment]::SetEnvironmentVariable('ProgramFiles(x86)','C:\Program Files (x86)','Process')
$env:PUB_CACHE='C:\Users\langwei\AppData\Local\Pub\Cache'
```

`flutter test` 缺 `APPDATA` 会崩在 `_globalConfigPath`；缺 `ProgramFiles(x86)` 会报
`%PROGRAMFILES(X86)% environment variable not found`。

**版本规则**（`scripts/version_bump.js` 自动执行，只改 pubspec + appVersion，不动 CHANGELOG）：
- `versionCode = YYMMDDNN`（NN 当日迭代，跨日归零）
- 显示版本 `v{主}.{次}.{NN}.{MMDD}`，写入 `lib/state/settings_controller.dart` 的 `appVersion`
- **跨日 NN 归零**：11-04 最后是 v9.0.6.1104，11-05 首次 bump 会变成 **v9.0.0.1105**（看起来像降级，实际是规则如此）
- pubspec 三段 `9.0.0` 保持不变，只有 `+versionCode` 变

**迭代打包流程**（用户说「打包」时）：
① CHANGELOG 写条目 → ② `node scripts\version_bump.js` → ③ `flutter build apk --release --target-platform android-arm64`
→ ④ arm64 拷桌面 `汇记账_v{显示版本}_手机版.apk`，删上一版桌面包。

**发版流程**（用户明确要求时才做）：在上面之后加 ⑤ `node scripts\release.js`
（git 提交推送 + GitHub Release 上传三架构包）。

**质量门**：每次改动 `flutter analyze` 必须 **No issues found**；`flutter test` 全过（当前 117 个）。

## 3. 当前进度快照（2026-11-05）

- **本地 HEAD** `f7f1873` = GitHub main = Release v8.0.1.1029
- **未提交**：约 47 个文件（11-03 预算功能 + 11-04 全天 UI/识别/弹窗/侧边栏），桌面 APK 已含全部改动
- **桌面当前包**：`汇记账_v9.0.6.1104_手机版.apk`（24.5 MB，arm64，debug 签名可自装）
- **CHANGELOG** 已备 v9.0.0.1104 ~ v9.0.6.1104 六个条目（发版 notes 取最上面一条或合并）

### 版本时间线（11-03 ~ 11-04，均未推 GitHub）

| 版本 | 主题 |
|---|---|
| v8.0.1.1029 | 已发布：无障碍自动记账首版 |
| （11-03 未发版内容，并入 v9.0.0.1104 条目） | 4 项修复 + 预算功能上线 + AI 文案清理 |
| v9.0.0.1104 | 预算页 miuix 改版（滑块消失修复）+ 设置删入口 + 识别规则扩充 + 千分位金额修复 |
| v9.0.1.1104 | 全应用 UI 革新：hero_kit 设计系统铺开 |
| v9.0.2.1104 | 首页预算概览卡 |
| v9.0.3.1104 | 首页堆叠卡 + 设置页改版 |
| v9.0.4.1104 | 首页真堆叠卡 + 居中毛玻璃弹层 |
| v9.0.5.1104 | 堆叠卡手感修复（点击卡死 / 跟手拖拽 / 卡牌堆视觉） |
| v9.0.6.1104 | 弹窗与侧边栏现代化（当前桌面包） |

### 关键未提交改动清单

**功能/数据**
- 预算：`budgets` + `category_budgets` 表（schema v6）、`BudgetRepository`、预算页、16 个测试
- 无障碍识别扩充：包名白名单 24 个 App、页面规则、成功短语 +3、千分位金额（三处正则）
- 设置页删除「预算管理」入口（入口只剩主页顶栏）

**UI/设计系统**
- `lib/ui/common/hero_kit.dart`：HeroCard / AnimatedSegmentedControl / AnimatedProgressBar /
  DonutRingPainter / IconTile / SectionHeader / DotLabel
- `lib/ui/common/app_dialog.dart`：`showAppDialog` 全屏毛玻璃居中弹窗
- 首页：月度收支 Hero、堆叠卡（`SummaryStack`）、账单图标底座、日期胶囊
- 记一笔 / 日历 Tab 改滑块分段；报销汇总 Hero + 滑块 Tab；存钱 Hero + 动画进度条
- 设置页：大标题 + 品牌头部卡 + 彩色图标分组
- 侧边栏：渐变 Hero 头部 + 彩色图标菜单
- 全局主题：AlertDialog 圆角 24、TextField 填充式圆角 14

## 4. 架构地图

Flutter（`lib/`）+ Android 原生（`android/`，MethodChannel `com.huijizhang.huiwanji/auto_record`）。
Provider 装配在 `lib/app.dart`（MultiProvider）；DB 单例 `DatabaseHelper`，schema 唯一数据源
`assets/db/schema.sql`（v6：budgets + category_budgets）。

```
lib/
  core/
    theme/app_theme.dart            # 明暗主题（miuix 色板 + M3），dialog/input 主题在此
    constants/categories.dart       # TxType、CategoryDef、AppCategories
    utils/formatters.dart           # Fmt 金额千分位/日期
  data/
    db/database_helper.dart         # 版本迁移（当前 v6）
    models/                         # transaction(含 imagePath)、budget、account_book…
    repositories/                   # transaction、account_book、budget、periodic、savings…
    services/                       # auto_record_service、notification_parser、ai_service、
                                    # category_icon_mirror、backup/csv 导入导出
  state/                            # home_controller、books_controller、auto_record_controller、
                                    # custom_categories、settings_controller
  ui/
    common/
      hero_kit.dart                 # ★ 设计系统（全应用复用）
      app_dialog.dart               # ★ showAppDialog 毛玻璃弹窗
      floating_block.dart           # 存钱悬浮块
      app_toast.dart  wheel_date_picker.dart  ai_icon_picker.dart …
    home/
      home_page.dart
      widgets/
        summary_stack.dart          # ★ 首页收支/预算堆叠卡（本次重点）
        month_summary_header.dart   # 收支渐变 Hero（compact 可选）
        budget_overview_card.dart   # 预算概览卡（compact / outerPadding 可选）
        bill_tile.dart  bill_list.dart  day_group_header.dart  home_top_bar.dart
    budget/budget_page.dart         # 完整预算页
    settings/settings_page.dart     # 大标题 + 彩色图标分组
    drawer/app_drawer.dart          # 渐变头部 + 彩色菜单
    calendar/  savings/  reimburse/  periodic/  quick_entry/  transaction/  onboarding/
android/.../kotlin/com/huijizhang/huiwanji/
  AutoRecordAccessibilityService.kt  # 无障碍主通道（详见 §5.1）
  NotificationListener.kt            # 通知兜底通道 + 共享常驻通知
  AutoRecordOverlay.kt               # 支付确认悬浮窗
  PageRuleRegistry.kt                # 页面识别规则表（AND 语义）
  MainActivity.kt                    # MethodChannel
android/app/src/main/res/xml/accessibility_config.xml   # 包名白名单（与 Kotlin 同步）
test/                                # flutter_test + sqflite_ffi 内存库范式（117 个）
```

**自动记账数据流（无障碍主通道）**：支付完成页 → `onAccessibilityEvent`（包名白名单 →
强成功短语 → 历史日期排除 → 列表页排除 → 聊天页排除（有 EditText 跳过）→
货币金额 → 不同金额 ≥4 视为列表 → 同笔 90s 弹窗指纹去重）→ `PageRuleRegistry` pageType →
截图（API 33+）→ `AutoRecordOverlay.show` → `enqueue` + `onNotificationCaptured`
→ Dart `NotificationParser.parse` → 语义去重/幂等 → 落库 → 刷首页。
**AI 精析仅对无障碍条目生效**（`item.pageType != null`）。**通知通道仅在无障碍未启用时兜底**。

## 5. 功能实现要点（接手重点）

### 5.1 无障碍自动记账
- 闸门常量都在 `AutoRecordAccessibilityService.kt` companion；诊断日志前缀 `A11Y`。
- **包名白名单 24 个**（微信/支付宝/云闪付/数币/美团×2/拼多多/京东/抖音×2/淘宝/天猫/
  京东金融/饿了么/大众点评/滴滴/携程/同程/12306/苏宁/唯品会/网易严选/闲鱼/转转）。
  **三处必须同步**：`PAY_PACKAGES`、`SOURCE_LABELS`、`accessibility_config.xml`；
  Android 11+ 包可见性还要加 `AndroidManifest.xml` 的 `<queries>`。
- 页面规则 `PageRuleRegistry.kt`（AND 语义，仅诊断标注）。
- **金额正则三处均支持千分位**（A11Y `MONEY_REGEX`、通知 `MONEY_REGEX`、Dart `NotificationParser`），
  取数值前先 `replace(",", "")`。`¥1,234.56` 此前被解析成 ¥1，已修。
- 成功短语新增：扣款成功 / 支付完成 / 付款完成。
- 状态链路：`isAccessibilityEnabled`（宽松匹配）+ `isAccessibilityConnected`；
  已授权未连接时 Dart 侧每 700ms 轮询 ~10s。
- 截图：API 33+ `takeScreenshot` → `filesDir/bill_screenshots/`。
- APK 为 debug 签名（可自装）；**勿开混淆**。

### 5.2 AI 增强
- 配置存 SharedPreferences（`ai_*`）；`AiService.chat` 走 OpenAI 兼容接口。
- AI 图标：占位名按描述确定性生成（FNV-1a），勿改回时间戳命名；SVG 入库前渲染校验。
- 图标镜像给原生悬浮窗：`CategoryIconMirror.sync`。

### 5.3 预算
- 表：`budgets`（账本×周期唯一，month/year）+ `category_budgets`（budget_id + category_key 唯一）；
  `category_key` 与 `transactions.category_icon` 同源。
- 运算下推 SQL：`BudgetRepository.report()` → `BudgetReport`。
- 入口：主页顶栏（设置页入口已删）+ 首页堆叠卡第二面 / 毛玻璃弹层。
- 允许只设分类预算不设总预算（自动建 0 额度总预算行）。

### 5.4 设计系统 hero_kit（11-04 沉淀，后续 UI 一律复用）
- **HeroCard**：渐变卡（蓝 `#2F6BFF→#6E97FF` / 红 `#E5484D→#FF7A68` / 绿 `#1FA971→#4ED4A5`），
  彩色柔投影，圆角 22。
- **AnimatedSegmentedControl**：滑块分段，**支持任意段数**（对齐按索引均匀分布，
  三分段停中间——别再拿 periodType 和中文 label 比较，那是滑块消失的根因）。
- **AnimatedProgressBar** / **DonutRingPainter** / **IconTile** / **SectionHeader** / **DotLabel**。
- 用 `withValues(alpha:)` 不用弃用的 `withOpacity`（analyze 会报 info，项目要求 0 issue）。

### 5.5 首页堆叠卡（SummaryStack）
- 两张卡真叠：前卡不透明，后卡下移 14px 露一条边（经典卡牌堆），**不要半透明整卡叠**（用户嫌脏）。
- 上下滑 / 点后卡 = 交换；点前卡 = 全屏毛玻璃弹层，两张完整卡居中弹出，右上角仅一个圆形 ×。
- **交换动画必须给每张卡稳定 `ValueKey`**，否则 AnimatedPositioned 子树身份变化会瞬移。
- **弹层必须 AnimatedBuilder 监听路由动画**——StatelessWidget 直接读 `animation.value`
  不会重建，停在 t=0 全透明吃掉点击，表现为「点击卡死」（已踩坑）。
- 毛玻璃 sigma 用常量（16），不要每帧重建 ImageFilter。
- 首次加载预算给白色圈占位，不缩成 0（堆叠需要稳定高度）。

### 5.6 设置页与侧边栏
- 设置：大标题 + 品牌头部卡 + 彩色图标分组（**不照搬渐变 Hero**，用户明确说照搬会很丑）。
- 侧边栏：渐变 Hero 头部（应用身份 + 一言 + 当前账本）+ 彩色图标菜单。
- AI 场景说明 = 长按「AI 增强」。

## 6. 质量约定

- `flutter analyze` **No issues found**（含 info；`withOpacity` 弃用也算 issue）。
- `flutter test` 全过（当前 **117** 个）。
- 测试范式照抄 `test/budget_test.dart`：`sqfliteFfiInit` + 内存库 + `executeScript(schema.sql)`。
- 提交信息风格：`release: ...` / `chore: ...` / `fix: ...`。
- **行尾混合**：老文件多为 CRLF，新写的 Dart 是 LF；`edit` 工具匹配失败先看行尾
  （报「只有行尾不同」就换 `\r\n` 或 `\n` 重试）。

## 7. 待办与已知事项

1. **发版**：全部未提交改动待用户明确要求后 `release.js` 推 GitHub；
   CHANGELOG 已备 v9.0.0~v9.0.6.1104 条目，发版 notes 可合并成一条。
2. 预算可选增强：每日结余提醒通知、预算桌面小组件、分类占比环形图表（均未做）。
3. 无障碍识别率依赖真机反馈：用户会给诊断日志，按日志调闸门常量与规则表。
4. 第三方记账 App 调研：静态分析止于组件/资源层（产物在 `%TEMP%\rea_shark`，**勿入仓**）。
5. 依赖升级：`flutter_miuix`、provider 等先跑全量测试再升。
6. 鸿蒙移植已启动：独立工程 qianji_ohos（与本目录平级），Dart 复用 + ArkTS 重写；
   lib/ 与 test/ 以本仓为上游，台账 `qianji_ohos/docs/SYNC_LOG.md`。
7. 确认类 AlertDialog（删除/导入确认等）已随全局主题变圆角 24，若用户仍嫌某几个丑再单独换 `showAppDialog`。
8. 快捷入口/账单详情等 bottom sheet 已是圆角 22 白卡，暂未换毛玻璃；如需统一可后续接。
