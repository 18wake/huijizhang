# 汇记账 HuiJiZhang

一款面向 Android 的本地记账应用。账本数据保存在设备上，支持手动记账，也可在授权后通过支付完成页和交易通知辅助录入。

[下载最新版](https://github.com/18wake/huijizhang/releases/latest) · [提交问题或建议](https://github.com/18wake/huijizhang/issues/new) · [更新日志](CHANGELOG.md)

## 功能

- **日常记账**：支出、收入、转账，分类、备注、钱包和账单截图。
- **自动记账**：Android 无障碍服务识别支付完成页，通知监听负责兜底，主通道可用时通知先等待 1.8 秒。同笔交易共用一个确认流程，写入失败保留重试，重放通过交易 ID 防止重复入账。识别后可确认分类，也可按设置静默入账。
- **账本与资产**：多账本、钱包、预算、储蓄计划、分期和周期账单。
- **订阅管理**：自定义订阅名称、金额、扣款日期、周期、提醒提前天数和支付平台；确认实际扣款后再记入流水。
- **查询与回顾**：关键词搜索、类型和时间筛选、日历、月度统计、报销账单。
- **数据管理**：CSV 导入导出、本地备份、应用锁、深色模式。

自动记账需要用户主动授予无障碍、通知读取和悬浮窗等系统权限。权限用途会在应用内说明，关闭权限后相应自动化功能不可用。
订阅扣款提醒使用 Android 本地通知；首次使用时需允许通知权限。提醒会安排未来 12 次扣款，并在打开订阅管理时刷新。

## 隐私与联网

账单和设置保存在本机 SQLite 与应用私有存储中。应用不提供账号同步或云端账本。Android 包声明网络权限，用于一言、更新日志和可选的 AI 接口。AI 默认关闭，开启智能匹配后，识别文本会发送到用户配置的服务。首页左上角的截图记账会在点击识别后发送所选图片，图片无法解析时尝试在本机提取文字，再交给模型处理。首次开启静默记账时可选择是否允许 AI 补分类。选择会保存在本机，之后可在「静默记账 AI 补分类」中更改。静默账单先按本地规则分类，只有仍为「其他」且已获同意时才调用模型。设置中的「截图辅助分类」默认关闭，开启后，未能分类的支付完成页截图可在入账后发送给模型。后台只更新未编辑的分类，采用 AI 结果的流水会显示 AI 标记。自动记账页面和通知的本地规则解析在设备上执行。

## 安装

前往 [GitHub Releases](https://github.com/18wake/huijizhang/releases/latest) 下载 `app-arm64-v8a-release.apk`。当前只发布 arm64-v8a 安装包，适用于 Android 7.0 及以上的兼容设备。安装更新前建议先备份账本数据。

## 从源码运行

环境要求：Flutter 3.35 或更高版本、JDK 17、Android SDK。仓库已包含 Android 工程。

```bash
flutter pub get
flutter run
```

## 构建 arm64 APK

项目只构建 arm64-v8a，不生成 armeabi-v7a、x86_64 或通用 APK。

```bash
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

产物：`build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`。通过同时指定目标平台与按 ABI 分包，只生成 arm64-v8a 安装包。

## 检查与测试

```bash
flutter analyze
flutter test
```

## 技术与目录

Flutter / Dart 负责界面、状态和业务逻辑；Android 原生 Kotlin 实现无障碍服务、通知监听和悬浮窗。数据使用本地 SQLite。

- `lib/`：Flutter 应用、数据层、状态管理和页面
- `android/`：Android 工程及原生自动记账服务
- `assets/db/schema.sql`：SQLite 数据库结构
- `docs/`：架构、数据模型和自动记账设计说明
- `test/`：Flutter 测试

## 反馈与许可

请到 [GitHub Issues](https://github.com/18wake/huijizhang/issues) 报告问题或提出建议。公开反馈中请勿附带账单截图、个人资料或 API 密钥。

本项目采用 [MIT License](LICENSE)。
