# 钱迹 v4.5.4 无障碍自动记账规则（逆向还原）

> 来源：`qianji_454_1234_gw.apk`（`com.mutangtech.qianji`，versionCode 1234 / versionName 4.5.4）
> 方法：jadx 1.5.7 反编译 + aapt2 解资源清单，静态还原规则 DSL 与全部页面规则。
> 用途：作为「汇记账」参考实现，复刻其识别能力。

---

## 1. 总体链路

```
AccessibilityService(com.google.android.accessibility.selecttospeak.SelectToSpeakService)
  └─ onAccessibilityEvent(event)
       ├─ 权益/开关校验（无权益直接 return）
       ├─ s9.b.a(packageName)          包名白名单，不在表内忽略
       ├─ fVar.b(event, sourceNode)     页面级闸门（微信/银联专用，防误触）
       ├─ 按包名决定延迟与 pass 名
       │    ├─ 微信      +150ms  "WX_TOKEN_PLATFORMID_VALUE" 常量
       │    ├─ 支付宝    +160ms  "alipay_fast"  / +450ms "alipay_fallback"（两遍扫）
       │    └─ 其它      +300ms  常量
       └─ Handler.postDelayed → SingleThreadExecutor("BillProcessThread")
            └─ C(pkg, rootNode, windowId, passName)
                 ├─ ba.d.a(rootNode, windowId) → 扁平化节点列表 allNodes（遍历整棵子树）
                 ├─ s9.b.b(pkg, rootNode, allNodes) → pageType（第一条命中的页面规则）
                 ├─ i9.d.a(pageType) → 该页面的字段提取器
                 ├─ 提取器.a(rootNode, allNodes) → BillInfo
                 ├─ 三道去重
                 └─ 广播 com.mutangtech.qianji.auto.GET_BILL_INFO（billInfo 作为 Parcelable extra）
                      └─ AutoRecordGetBillInfoReceiver → AutoBillFloatingService（悬浮窗确认/静默入账）
```

关键常量：

| 常量 | 值 | 位置 |
| --- | --- | --- |
| 页面延迟·微信 | 150ms | `SelectToSpeakService.onAccessibilityEvent` |
| 页面延迟·支付宝 | 160ms（fast）/ 450ms（fallback） | 同上 |
| 页面延迟·其它 | 300ms | 同上 |
| 服务连接超时提示 | 3000ms | `SelectToSpeakService.onCreate` |
| 组合去重窗口 | 120000ms | `C()` 内 `f6296a` |
| 无时间账单去重窗口 | 60000ms | `jj.k.PERMIT_INTERVAL_1` |
| 无时间账单（含标题）去重 | 3600000ms（1 小时） | `hb.a._1HOUR` |
| 日志节流 | 1500ms | `onAccessibilityEvent` |
| `AddBillActivity` 外部调用频控 | 3000ms | `AddBillIntentAct.FREQUENCY_LIMIT_TIME` |

### 无障碍服务配置

`res/xml/accessibility_service_config.xml`（资源 `0x7f150001` → `res/-N.xml`）：

| 属性 | 值 | 含义 |
| --- | --- | --- |
| `accessibilityEventTypes` | `0x820` | `TYPE_WINDOW_STATE_CHANGED`(0x20) + `TYPE_WINDOW_CONTENT_CHANGED`(0x800) |
| `packageNames` | 见下 | 只监听这些包 |
| `accessibilityFeedbackType` | `0xffffffff` | 全类型 |
| `notificationTimeout` | 10ms | 事件合并窗口 |
| `accessibilityFlags` | `0x5b` | `REPORT_VIEW_IDS`(0x1) + `INCLUDE_NOT_IMPORTANT_VIEWS`(0x2) + `REQUEST_ENHANCED_WEB_ACCESSIBILITY`(0x8) + `RETRIEVE_INTERACTIVE_WINDOWS`(0x10) + `REQUEST_TOUCH_EXPLORATION_MODE`(0x40) |
| `canRetrieveWindowContent` | true | 必须 |
| `canRequestEnhancedWebAccessibility` | true | 读 WebView |
| `canTakeScreenshot` | true | 支付页截图 |

监听包（字符串资源 `auto_accessibility_app_packages`）：

```
com.eg.android.AlipayGphone, com.tencent.mm, cn.gov.pbc.dcep, com.unionpay,
com.ss.android.ugc.aweme, com.sankuai.meituan, com.sankuai.meituan.takeoutnew,
com.xunmeng.pinduoduo, com.jingdong.app.mall, com.taobao.taobao, me.ele
```

> 清单里 `packageNames` 有 11 个，但代码里 `s9.b` 只注册了 7 个规则提供者；
> 差额（数字人民币、美团外卖、饿了么）在代码里没有对应的 `aa.f` 规则提供者，
> 即系统会向其派发无障碍事件，但 `s9.b` 查不到规则，直接忽略。
> 淘宝有 `o9` 规则类，但也没有注册提供者，同样不会生效。

---

## 2. 规则 DSL

### 2.1 包级规则提供者 `aa.f`

```java
interface f {
    List<s9.a> a();                                    // 该 App 的全部页面规则，按顺序匹配
    boolean b(AccessibilityEvent e, AccessibilityNodeInfo node);  // 页面闸门
    String getPackageName();
}
```

`b()` 返回 `true` 表示「这个事件值得处理」，返回 `false` 直接丢弃事件。

| 实现 | 包名 | 页面数 | 闸门逻辑 |
| --- | --- | --- | --- |
| `aa.h` | `com.tencent.mm` | 13 | 记录是否在 `LauncherUI`；离开主界面后置 `f257b`，进入主界面则 `f256a=true` 并返回 false（首页不处理） |
| `aa.a` | `com.eg.android.AlipayGphone` | 16 | 恒 `true` |
| `aa.e` | `com.xunmeng.pinduoduo` | 3 | 恒 `true` |
| `aa.g` | `com.unionpay` | 5 | 同微信，但 `f255d=true` 默认放行 |
| `aa.c` | `com.jingdong.app.mall` | 6 | 恒 `true` |
| `aa.d` | `com.sankuai.meituan` | 10 | 恒 `true` |
| `aa.b` | `com.ss.android.ugc.aweme` | 4 | 恒 `true` |

### 2.2 页面规则 `s9.a`

```java
abstract class a {
    String pageType;              // 页面标识，如 "WeChatBillDetail"
    List<r9.g> matchers;          // 必须全部成立才算命中
    boolean b(rootNode, allNodes)
        // 1) 先跑所有 r9.c（跨节点集合匹配，如「禁止共存」「文本序列」）
        // 2) 再逐条跑普通 matcher，任一失败即整条规则不成立
}
```

命中语义是 **AND**：`matchers` 里每一项都必须为真。

### 2.3 匹配器 `r9.g`

| 实现 | 语义 |
| --- | --- |
| `r9.k` | 文本匹配器，核心。字段：`matchType / value / elementType / skipElementTypeCheck` |
| `r9.d` | `viewId` 匹配（`getViewIdResourceName()`），可附加 `elementType` |
| `r9.h` | **OR** 组合：任一子 matcher 成立即可 |
| `r9.i` | 仅按控件类型匹配（`r9.a`） |
| `r9.b` | **禁止共存**（`ForbiddenCoexistAllMatcher`）：所有子 matcher 不能同时命中 |
| `r9.l` | **文本序列**（`TextSequenceMatcher`）：在扁平节点列表中连续出现 |
| `r9.c` | 集合级匹配接口，`b(allNodes)` 形式 |

`r9.f` 匹配类型：

| 枚举 | 语义 |
| --- | --- |
| `EXACT_TEXT` | 完全相等 |
| `CONTAINS_TEXT` | 包含 |
| `STARTS_WITH_TEXT` | 前缀 |
| `ENDS_WITH_TEXT` | 后缀 |
| `REGEX_TEXT` | 正则 `find()` |
| `ID_MATCH` | `viewId` 完全相等 |

`r9.a` 控件类型：

```
TextView, Image, ImageView, Button, View, ViewGroup, WebView,
FrameLayout, LinearLayout, FlattenUIText(com.lynx.tasm.behavior.ui.text.FlattenUIText)
```

### 2.4 文本取值规则（`r9.k.a`）

1. 取 `node.getText()`，`trim()` 后非空则用；
2. 否则取 `node.getContentDescription()`，`trim()`；
3. 两者都空 → 不匹配。

`r9.k.c()` 还要求：未显式指定 `elementType` 且 `skipElementTypeCheck=false` 时，
控件类型必须属于 `TextView/ImageView/Image/Button/View/FlattenUIText`。

### 2.5 字段提取器

```java
class i9.f {                 // 一个字段的提取规则
    r9.g trigger;            // 触发匹配器
    i9.g offset;             // 取值锚点（相对 trigger）
    i9.k extractor;          // 取值函数
    String key;              // 写入 map 的键
    String extraKey;         // 可选：原始文本另存一份
}
```

锚点 `i9.g`：

| 类型 | 语义 |
| --- | --- |
| `a` Current | 直接用 trigger 命中的节点 |
| `b` Next | 用下一个节点 |
| `c` NextByType | 向下找第一个指定控件类型且有文本的节点 |
| `d` NextMatch | 向下最多 `maxSteps`（默认 10）步内找满足 matcher 的节点 |
| `e` NextTextExcludeText | 向下找第一个文本不等于 `excludeText` 的节点 |
| `f` NextTextNotEmpty | 向下找第一个文本非空、且控件类型不在排除列表的节点 |
| `g` Previous | 用上一个节点 |
| `h` PreviousTextNotEmpty | 向上找第一个文本非空、控件类型不在排除列表的节点 |

取值函数 `i9.k`：

| 实现 | 语义 |
| --- | --- |
| `i9.a` | 通用金额：正则清洗后 `toDouble` |
| `i9.i` | 原样返回文本 |
| `i9.j` | 仅当匹配日期正则才返回 |
| `i9.h` | 备注清洗：纯字母数字超过 20 字符视为无效 |
| `q9.b.a/b/d` | 微信：从「立减/共优惠/优惠」文本里抠金额 |
| `q9.b.c` | 微信：去掉「金额」前缀再解析 |
| `j9.a.c` | 支付宝：取交易详情节点父级下第一个非图片节点的文本 |
| `j9.d.a` | 支付宝：取负数金额（优惠） |
| 其它 | 各页面自定义 |

### 2.6 结果模型 `BillInfo`

| 字段 | 含义 |
| --- | --- |
| `amount` | 金额（取绝对值，`Math.abs`） |
| `type` | 0 支出 / 1 收入 / 2 转账 / 5 其它（`BillInfo.a.b()`：`0,5,3,2` 视为可记账） |
| `description` | 备注/商户描述 |
| `from` | 来源 App（`WeChat` / `AliPay` / `PDD` / `Taobao` / `JingDong` / `UnionPay` / `MeiTuan` / `DouYin`） |
| `timeInMillSec` + `timeStr` | 时间 |
| `outAsset` / `inAsset` | 转出/转入资产（钱包） |
| `merchantName` | 商户名 |
| `feeAmount` | 手续费/优惠（负数表示优惠） |
| `screenshotFilePath` | 支付页截图路径 |
| `pageTitle` | 页面标题（多条规则用来回填备注） |

**金额解析**（`i9.a.c`）：

```
1. 去掉 "+"
2. 若非 skipCheck 模式，先过金额正则：
   ^(?:已支付|支出|收入)?\s*(?:[-+][¥￥]|[¥￥][-+]|[-+]|[¥￥])?(?:\d{1,3}(?:,\d{3}){0,2}|\d{1,9})(?:\.\d{1,2})?(?:元)?$
3. 去掉 "已支付|支出|收入|元" 与 "[¥￥,\s]"
4. toDouble
```

**时间解析**（`ba.d.e`）支持三种格式：

| 格式 | 示例 |
| --- | --- |
| `年/月/日 时:分:秒` | `2026年11月20日 12:34:56` |
| `年-月-日 时:分` | `2026-11-20 12:34` |
| `月日 时:分` | `11月20日 12:34` |

---

## 3. 三道去重

`SelectToSpeakService.C()` 内依次执行：

| # | 方法 | 键 | 窗口 | 作用 |
| --- | --- | --- | --- | --- |
| ① | `t(BillInfo)` | `from_type_金额_标题` | 1 小时 | 无时间账单、同金额同标题重复 |
| ② | `u(BillInfo)` | `from_type_金额` | 60 秒 | 无时间账单、同金额重复 |
| ③ | `f6296a` Map | `windowId_from_type_[time]金额` | 120 秒 | 支付宝 fast/fallback 两遍扫同一页时合并 |

③ 额外规则：若 `billMark` 与上一条完全相同，也直接判重复（`wm.k.c(strR, this.f6297b)`）。

通过去重后 → `s(windowId, billInfo)` → Android 30+ 走 `com.google.android.accessibility.selecttospeak.a`（带截图），
低版本直接 `A(billInfo)` → `sendBroadcast(GET_BILL_INFO)`。

---

## 4. 微信规则（13 条）

包名 `com.tencent.mm`，规则类在 `z9.*`，提取器在 `q9.*`。

| # | pageType | 命中特征 | 提取要点 | 类型 |
| --- | --- | --- | --- | --- |
| 1 | `WeChatBillDetail` | `当前状态` + 时间标签(OR) + 状态(OR：支付成功/已存入/收款成功/交易成功/已收钱/`已退款\(￥\d+\.?\d*\)`) | 金额：`支付金额/转账金额/收款金额/提现金额` 的下一节点；时间：`支付/转账/收款/到账/时间`；备注：`付款方留言/转账说明/备注/商品/收款方备注`；商户全称、支付方式、服务费；优惠：`共优惠￥x元`、`立减￥x`、`优惠` 的下一节点 | 由 `billType` 条件判定 |
| 2 | `WeChatTransferDetailWaiting` | 首页 4 tab **禁止共存** + `^待(.*)收款$` + `待你收款/等待对方确认收款` + 金额 + 时间(OR) | 备注回填「转账给{名字}」；**只识别不产账**（未到账） | — |
| 3 | `WeChatPaySuccess` | 状态(OR：支付成功/充值成功) + 金额 + **禁止共存**(首页/点单) + **禁止共存**(支付成功/去下单) | 金额也支持 `实付金额/实际支付/支出/收入：¥x`；时间取当前时间 | 支出 |
| 4 | `WechatPersonalRedPacketSend` | 文本以 `的红包` 结尾 + 红包金额(OR：`红包金额(\d+\.\d{2})元，等待对方领取`/`^(\d+)个红包共([0-9]+(\.[0-9]{2}))元$`) | — | 收入 |
| 5 | `WechatPersonalRedPacketReceive` | `的红包` + `^(\d+\.\d{2})$` + `^(\d+\.\d{2})元$` | — | — |
| 6 | `WechatPersonalRedPacketReceive2` | `的红包` + `^\d+\.\d{2}$` + `元` + `返回`/`更多`(ImageView) | — | — |
| 7 | `WeChatTransferDetail` | `转账-转给` 前缀 + 当前状态 + 转账时间 + 支付方式 | 收款方/付款方式 | — |
| 8 | `WeChatTransferInDetail` | `商家转账-来自` + 付款商家 + 收款方式 + 转账时间 | — | — |
| 9 | `WechatGroupRedPacketDetail` | `的红包` + `元` + 领取状态(OR：`^已?领取(\d+)/(\d+)个(，共(\d+\.\d{2})/(\d+\.\d{2})元)?$`/`^.*\d+.*被抢光$`) + `返回`/`更多`(ImageView) | 金额为 `元` 的上一节点 `^\d+\.\d{2}$`；无金额则整页作废 | 收入 |
| 10 | `WechatWithdrawSuccess` | `零钱提现` + `发起提现申请` + `提现金额` + `到账银行卡` | — | — |
| 11 | `WechatWithdrawDetail` | `零钱提现-` 前缀 + 当前状态 + 发起提现 + 提现金额 + 申请时间 + 到账时间 | — | — |
| 12 | `WechatChargeDetail` | `零钱充值-` 前缀 + 当前状态 + 充值完成 + 充值时间 + 支付方式 | 金额取 `零钱充值-来自` 下一 TextView；强制「零钱充值」 | 转账(2) |
| 13 | `WechatPayPassword` | 键盘 id：`tenpay_keyboard_1/2/3`(TextView)、`tenpay_keyboard_d`(Button) + `完成` + `密码框,共六位数字` + `付款方式` + 金额 | **静默规则**：`i9.d` 映射表里没有它的提取器，命中后不会产出账单 | — |

> `WeChatBillDetail` 的类型判定：`微信红包-发给` → from=`RedPacketSend`；`提现金额` → 2；
> 收入类标题（`转账-来自`/`经营收款-来自`/`微信红包-来自`/`二维码收款-`/`收入 ¥x`）→ 1。

---

## 5. 支付宝规则（16 条）

包名 `com.eg.android.AlipayGphone`，规则在 `t9.*`，提取器在 `j9.*`。走 fast(160ms)+fallback(450ms) 双扫，`alipay_fast` 只接受 `AlipayPaySuccess`。

| # | pageType | 命中特征 | 提取要点 |
| --- | --- | --- | --- |
| 1 | `AlipayPaySuccess` | `支付成功` + 金额 + (正则 `^支付成功￥\d+\.\d+$` + `完成`Button) | 金额 |
| 2 | `AlipayBillDetail` | 金额(OR：非小写 8 位纯数字 / 带 ¥、.、已支付、支出、收入) + 时间(OR) + 支付/收款方式 + 商品/转账说明等 + `交易详情` | 金额两种锚点；备注=商品说明+付款备注；`-收益发放` → 收入；`收款成功` → 收入；`提现到+处理进度` → 转账；`余额充值` → 转账；`还款成功` → 转账 |
| 3 | `AlipayCharge` | `充值成功` + `付款方式` + 金额 | — |
| 4 | `AlipayChargeDetail` | `余额明细详情` + `余额充值` + `支付时间` + `对方账户` + 金额 | 金额下一节点 |
| 5 | `AlipayQRCodeReceiveDetail` | `账单详情` + `当前状态` + `已收款` + `收款时间` | — |
| 6 | `AlipaySendRedPacket` | `发的红包` + `已领取(\d+)/(\d+)个，共(\d+\.\d{2})/(\d+\.\d{2})元` + 退回提示 + `查看红包记录` | — |
| 7 | `AlipayTransferIn` | WebView + `转入成功` + 金额 + `完成`Button + `返回`FrameLayout | — |
| 8 | `AlipayTransferOut` | `转出成功` + `¥` + 金额 + `到账账户` + `完成` | — |
| 9 | `AlipayTransfer` | `转账成功` + (交易方式/付款方式) + `收款方` + 金额 | — |
| 10 | `AlipayWithdrawDetail` | `余额明细详情` + `余额提现` + `支付时间` + `付款方式` + `对方账户` + 金额 | — |
| 11 | `AlipayWithdraw` | `提现成功` + `提现金额` + `到账银行卡` + 金额 + `完成` | — |
| 12 | `AlipayYuLiBaoIncomeDetail` | `收益` + `收益到账` + `收益发放：` + `余额` + 金额 | — |
| 13 | `AlipayYuLiBaoTransferInDetail` | `转入详情`(WebView) + `转入` + `成功转入` + `转入到：` + `付款账号：` + `余额` + 金额 | 正则抠「付款账号」「转入到」 |
| 14 | `AlipayYuLiBaoTransferInSuccess` | `转入成功` + `付款方式` + `开始计算收益` + `收益到账` | — |
| 15 | `AlipayYuLiBaoTransferOutDetail` | `转出详情`(WebView) + `转出到` + `成功转出` + `从哪转出：` + `收款账号：` + 金额 | 正则抠「从哪转出」「收款账号」 |
| 16 | `AlipayYuLiBaoTransferOutSuccess` | `快赎结果页状态`(Image) + `转出成功` + `收款账号` + 金额 | — |

**优惠券聚合**（`j9.d`）：支付宝账单页会额外扫 16 类优惠 key，
命中则把负数金额累加进 `feeAmount`：

```
couponPeng, couponPengYouHui, couponBankDiscount, couponSaoMaHB, couponBaiCi,
couponAlipayDiscount, couponShiPinHB, couponHuaBeiDiscount, couponHongBao,
pengyouri, xianJinDiJiaQuan, couponDaoDianZhiFuHB, couponDaoDianLiJianQuan,
couponMeiRiBiJian, couponFulijinDikou, couponPinPaiYouHui
```

对应文案（正则/精确）：
`碰一下立减`、`碰一下餐饮立减优惠`、`.*银行(立减金?|满减)`、`到店扫码支付红包`、
`百次立减`、`支付宝立减`、`视频红包`、`花呗立减`、`红包`、`碰友日立减`、
`现金抵价券`、`到店支付红包`、`到店支付立减券`、`.*每日必减`、`.*福利金抵扣`、`品牌商家立减优惠`。

---

## 6. 其它 App 规则

### 拼多多 `com.xunmeng.pinduoduo`（3 条）

| pageType | 要点 |
| --- | --- |
| `PddOrderDetail` | 备注/时间/支付方式/`确认收货后自动付款`/`拼单价`/`平台优惠`/`实付` |
| `PddPayFirstDialog` | `.*确认收货后，自动付款¥(\d+(\.\d{1,2})?).*` |
| `PddWalletBillDetail` | 商户名=上一节点；商品详情/支付时间/支付方式=下一节点；优惠 |

### 银联 `com.unionpay`（5 条）

`UnionpayBillDetail`、`UnionpayPaySuccess`、`UnionpayTransferSuccess`、
`UnionpayTransferDetail`、`UnionpayMessageOrderDetail`。
与服务闸门一致：`com.unionpay.activity.UPActivityMain` 为首页，跳过。

### 京东 `com.jingdong.app.mall`（6 条）

`JingDongWalletBillDetail`、`JingDongWalletBillDetailV2`、`JingDongAihuishouOrderDetail`、
`JingDongOrderDetail`、`JingDongOrderWeb`、`JingDongPaySuccess`。

### 淘宝 `com.taobao.taobao`（2 条）

| pageType | 要点 |
| --- | --- |
| `TaoBaoOrderDetailHuafei` | `话费充值-` 前缀 + `实付款` 下一节点（`^\d{1,8}$`，排除含 `*`/空格的） |
| `TaoBaoOrderDetailSuccess` | 结构同 `o9.b`：`实付款` + 金额 + 商户名（上一节点）+ 备注 + 时间 |

> 注：这两条规则虽有实现，但 `aa.*` 从未注册 `com.taobao.taobao` 提供者，
> 因此 `s9.b` 查不到规则，实际不会触发。

### 美团 `com.sankuai.meituan`（10 条）

`MeiTuanOrderDetail`、`MeiTuanVoucherDetail`、`MeiTuanVoucherSuccessDetail`、
`MeiTuanGrouponDetail`、`MeiTuanMovieDetail`、`MeiTuanDeliveryDetail`、
`MeiTuanErrandDetail`、`MeiTuanChargeOrderDetail`、`MeiTuanBikeOrderDetail`、`MeiTuanPaySuccess`。

### 抖音 `com.ss.android.ugc.aweme`（4 条）

`DouyingPaySuccess`、`DouyingWalletBillDetail`、`DouyingTransferWaiting`、`DouyingTransferReceived`。

---

## 7. 复刻要点（给汇记账用）

1. **双 pass 是关键**：支付宝页面渲染慢，160ms 先扫一次拿「支付成功」，
   450ms 再扫一次兜底拿完整账单详情；两次用 `windowId+金额+时间` 合并。
2. **页面识别用 AND 语义**：多个特征文本同时出现才认，单靠一个「支付成功」会误触。
3. **禁止共存（`r9.b`）用于排除干扰页**：例如「首页/点单/发现/我」四个 tab 同时存在时，
   说明还在微信主界面，不是账单页。
4. **取值锚点比正则更稳**：`标签 → 下一节点` 这种结构关系，比在整页文本里 grep 金额可靠。
5. **金额正则要兼容千分位**：`\d{1,3}(?:,\d{3}){0,2}|\d{1,9}`。
6. **去重三层**：同页重复（120s）、同金额短时（60s）、同金额同标题长时（1h）。
7. **备注清洗**：纯字母数字且 >20 字符的「备注」多半是订单号，应丢弃。
8. **截图能力**：`canTakeScreenshot=true` + Android 30+ 才走截图路径，低版本降级为无截图。
