# 记账本 · Pocket Book

一句话记账的 Android 记账 App，用 Flutter 写的。打开就是输入框，打一行「炒饭10 奶茶5」回车就记完；首页显示今日已花和今天还能花多少，额度按月预算摊到每天，超支就变红。数据只存在手机本地，不联网、不需要账号。

| 今日 | 账单 | 设置 |
|:---:|:---:|:---:|
| <img src="docs/screenshots/today.jpg" width="230"> | <img src="docs/screenshots/bills.jpg" width="230"> | <img src="docs/screenshots/settings.jpg" width="230"> |

## 安装（Android）

**方式一：直接装 APK（推荐）**

1. 在 [Releases](https://github.com/yvgui2004/pocket-book/releases) 下载最新的 `pocket-book-*.apk`（安装包不放在仓库里，改由 Release 提供）
2. 把 APK 传到手机上：数据线拷到手机存储、或用微信 / QQ 传到「文件传输助手」再点开
3. 在手机上点击 APK 安装。首次会提示「不允许安装未知应用」，点「设置」→ 打开「允许来自此来源的应用」→ 返回继续安装
4. 装好打开即可用，不需要注册、不需要联网

如果微信里点开被拦，选「用其他应用打开」→「软件包安装程序」；小米 / OPPO / vivo 等机型可能还要在「安全中心」里再确认一次。

**方式二：自己编译**

```bash
flutter pub get
flutter build apk --release
# 产物：build/app/outputs/flutter-apk/app-release.apk
```

要求：Android 6.0 及以上；Dart SDK ≥ 3.13，Flutter 3。

> 数据全部存在手机本地 SQLite 里，换手机或卸载重装不会自动同步，卸载即清空。

## 功能

- **一句话批量记账**：空格、中英文逗号、顿号、分号、换行都能分隔，金额写在名称前后都行，纯数字记为「未命名」
- **可选 AI 理解（默认关）**：句子里有「昨天」「AA」「一共」或多笔混在一起时，本地规则拿不准，可交给模型解析；结果先出确认卡，单条可改，确认后才记账。只发送当前这一句话，账本和历史记录不会上传
- **问账本（需开 AI）**：首页右上角对话按钮，直接问「这个月吃饭花了多少」「本周还剩多少」，也可以说「记一笔 20 元奶茶」。模型只调用本地工具取数或生成记账草稿，汇总在手机上算，草稿要你确认后才落库，确认后还能撤销；最近 8 条问答留在本机，只把问题和本次查到的数字发给模型
- **额度实时算**：今日剩余 = 本月剩余 ÷ 本月剩余天数（含今天）− 今日已花；本周额度在周首日（每月 1 / 8 / 15 / 22 / 29 日）锁定，周内超支只在当周扣减，本周每日可用会比本月每日可用掉得更快；本月、本周两条进度条与剩余天数、每日可用、日均消费同屏显示
- **本地观察**：今日页信息栏下方一条观察，提示本周已超支、今天超出每日可用、月底按当前速度会花多少、本周比上一个等长窗口多花多少、某样东西比上月同期明显多花；点开看全部，× 本次运行内关闭，重新打开 App 后恢复。纯本地计算，不联网、不推通知
- **账单页日历**：按天显示花费热力（绿 / 黄 / 橙 / 红四档，基准是月预算 ÷ 30），点某天看明细，可往历史日期补记
- **本地存储**：sqflite 单机数据库，没有账号、没有网络请求
- **导出、导入与桌面 MCP**：设置里导出 SQLite 快照，也可以从快照合并或覆盖恢复；仓库自带只读 MCP 服务，桌面端 Claude 等 agent 可以直接查这份账本
- **主题与字号**：跟随系统 / 按时间自动切换 / 浅色 / 深色，字体大小可调

## 技术

### 额度怎么算

本周以每月 1 / 8 / 15 / 22 / 29 日为起点切段，月底不足 7 天也算一段：

```
本月每日可用 = 本月剩余预算 ÷ 本月剩余天数（含今天）
本周总预算   = 周首日当天的本月每日可用 × 本周天数   ← 只在周首日算一次
本周每日可用 = 本周剩余预算 ÷ 本周剩余天数（含今天）
```

所以周首日三项额度相等；周中如果前两天花超了，本周每日可用会比本月每日可用跌得更快，提醒你当周内把超支拉平，不拖累整月。前面几周省下的钱会自动摊到后面几周。

Flutter 3（Dart），sqflite 本地数据库，输入解析器自己写。

```
lib/
├── main.dart          入口、主题模式（跟随系统 / 按时间 / 浅色 / 深色）
├── parser.dart        一句话输入解析（「炒饭10 奶茶5」→ 两条记录）
├── models.dart        Entry / DraftEntry / ParseItem
├── db.dart            sqflite 存取
├── export.dart        导出 SQLite 快照（系统另存为）
├── import.dart        从快照只读导入、合并或覆盖
├── app_state.dart     预算、当日 / 本周 / 本月统计、字号、AI 配置、状态通知
├── insights.dart      本地观察规则（本周超支、月底预测、周环比）
├── theme.dart         浅色 / 深色配色
├── agent/             可选 AI：输入触发、提示词、响应校验、Key 存储
│   ├── tools.dart     问账本的工具（汇总 / 明细 / 排行 / 额度 / 起草）
│   └── ask_agent.dart 工具调用循环（最多 3 轮）
├── widgets/           确认卡、草稿编辑与观察条
└── pages/
    ├── today_page.dart     今日：输入、今日已花 / 剩余、月度与周度进度
    ├── ask_page.dart       问账本：自然语言查账
    ├── bills_page.dart     账单：日历热力、当日明细、年视图、本月合计、补记
    ├── search_page.dart    搜索：名称 / 金额 / 日期，支持全角数字
    └── settings_page.dart  设置：每月预算、字体大小、主题、导出账本
```

仓库根目录的 `mcp/ledger_mcp.py` 是桌面侧只读 MCP 服务。

### 可选：AI 理解

默认关闭，关闭时完全离线，行为与旧版一致。打开方式：设置 → AI 理解 → 选服务商（DeepSeek / 百炼兼容模式 / Anthropic 原生协议 / 自定义），填接口地址、模型和 API Key。

只有本地正则「拿不准」时才调用模型：没解析出金额、名称里带日期词 / 分摊词 / 残留数字、句子过长。模型返回的 JSON 会先整体校验（金额、日期范围、条数），坏一条就整包丢弃，不会只记一半。API Key 存在 Android Keystore（flutter_secure_storage），不写进 SQLite。

### 问账本（查账 + 起草）

设置里打开 AI 理解后，首页右上角出现对话按钮。模型拿不到整本账，只能调用五个工具，其中四个只读：

- `ledger_summary`：某个时间范围的总额、笔数、天数、日均
- `ledger_search`：按名称关键词查明细，最多 20 条
- `ledger_top_names`：按名称汇总排行
- `budget_status`：本月预算、剩余、每日可用，以及本周额度
- `add_entries`：用户明确要求记账时，生成 1-5 条待确认草稿，本身不写入

一次问答最多 3 轮工具调用，聚合在 Dart 里算完再回给模型，模型只负责选范围和读数。起草的草稿会出现在回答下方，沿用记账确认卡：逐条可改、可删、可整组取消，点「记上 N 笔」后才落库，来源标记为 AI。模型不能改账、删账，也不能跳过确认。发给模型的只有问题和本次查到的数字，整本账不上传。

### 导出账本与桌面 MCP

设置 → 导出账本 → 系统「另存为」，得到一份 SQLite 快照（默认名 `pocket_book_YYYYMMDD.db`）。导出前会先关闭数据库把 WAL 落盘；快照里只有账本数据，没有 API Key。

仓库自带一个只用 Python 标准库的 MCP 服务，让桌面端 agent 直接查这份快照：

```bash
python mcp/ledger_mcp.py --db C:\path\pocket_book_20261204.db
```

它提供 5 个只读工具：`ledger_summary`、`ledger_search`、`ledger_top_names`、`ledger_budget_status`、`ledger_entries`（任意起止日期）。规则与 App 一致：本周按每月 1/8/15/22/29 日分段、额度在周首日锁定。每次调用都重新读文件，重新导出后不用重启服务。加 `--today 2026-12-04` 可以固定“今天”复现结果。

Claude Desktop 的 `claude_desktop_config.json`：

```json
{
  "mcpServers": {
    "pocket-book": {
      "command": "python",
      "args": [
        "C:\\path\\pocket-book\\mcp\\ledger_mcp.py",
        "--db",
        "C:\\path\\pocket_book_20261204.db"
      ]
    }
  }
}
```

Claude Code：

```bash
claude mcp add pocket-book -- python C:\path\pocket-book\mcp\ledger_mcp.py --db C:\path\pocket_book_20261204.db
```

测试：`python mcp/test_ledger_mcp.py`（单元 + stdio 握手集成，12 个用例）。

联网评测（需自备 Key，不在 CI 里跑）：

```bash
POCKET_BOOK_AI_KEY=sk-... dart run tools/agent_eval.dart
```

评测集会打印条数完全一致率与字段准确率，用例在 `test/fixtures/agent_golden.jsonl`。

想在模拟器上不花额度跑通全链路（确认卡、编辑、落库），用 debug 包 + 本地 mock：

```bash
python tools/mock_ai_server.py          # 监听 18080
adb reverse tcp:18080 tcp:18080         # 设备 127.0.0.1:18080 → 本机
```

设置里接口地址填 `http://127.0.0.1:18080/v1`，模型和 Key 随便填。debug 包允许明文 HTTP，release 包不允许。

测试：`test/week_test.dart`（周额度与超支）、`test/insights_test.dart`（本地观察规则）、`test/insight_widget_test.dart`（观察条交互）、`test/tools_test.dart`（账本工具与起草校验）、`test/agent_loop_test.dart`（工具循环）、`test/ai_client_tools_test.dart`（OpenAI 工具协议）、`test/anthropic_client_test.dart`（Anthropic 原生协议）、`test/ask_http_test.dart`（真实 HTTP 工具循环）、`test/ask_page_test.dart`（问账本页面、确认落库与撤销）、`test/ask_history_test.dart`（问答历史）、`test/export_test.dart`（导出结果提示）、`test/import_test.dart`（合并 / 覆盖导入）、`test/search_test.dart`（搜索解析）、`test/layout_test.dart`（多尺寸不溢出）。CI 会跑 `flutter analyze`、`flutter test` 和 `python mcp/test_ledger_mcp.py`。

## 其他文件

- `docs/prototypes/`：动手写 Flutter 之前的 HTML 原型（完整原型、信息栏与年历、搜索功能），先跑通交互再实现
- `docs/screenshots/`：界面截图
- `demo/`：原型演示视频（横屏 / 竖屏）、渲染与截图脚本
- `CHANGELOG.md`：版本更新记录

---

# Pocket Book (English)

A minimalist Android expense tracker built with Flutter. Open the app and you're already at the input box: type `炒饭10 奶茶5` (fried-rice 10, milk-tea 5) and both entries are recorded. The home screen shows today's spending and how much is left for today, derived from a monthly budget split across the days of the month — overspend turns red. Everything stays in a local SQLite database: no account, no network.

## Install (Android)

Download the latest APK from [Releases](https://github.com/yvgui2004/pocket-book/releases), copy it to the phone, tap to install, and allow installing from unknown sources when prompted. Requirements: Android 6.0+. To build it yourself: `flutter pub get && flutter build apk --release`.

Data lives only on the device (SQLite); uninstalling clears it.

## Features

- **One-line batch entry** — split items by spaces, commas, enumeration marks or newlines; the amount can come before or after the name
- **Optional AI parsing (off by default)** — when a sentence has dates, split bills or several items mixed together, it can be sent to your own model; the parsed result is shown for confirmation before saving. Only the current sentence leaves the device
- **Ask the ledger (AI required)** — a chat button on the Today page. The model can call four read-only local tools (summary, search, top names, budget status) and one drafting tool that never writes; aggregation happens on the device, drafts are saved only after you confirm (and can be undone), the last 8 Q&As stay on device, and the model never receives the whole ledger
- **Live allowance** — today's spending and remainder, plus monthly and weekly progress bars with days left, daily allowance and daily average
- **Local insights** — a single banner under the stats: week overspent, today over the daily allowance, month-end forecast at the current pace, this week vs the previous equal-length window, and a category that jumped versus the same days last month. Tap for all; × hides it until the app is reopened. Calculated on device, no network, no notifications
- **Bills calendar** — per-day heat colours (green / yellow / orange / red, benchmark = monthly budget ÷ 30), tap a day for details, back-dated entries
- **Local only** — sqflite on device, no accounts, no network calls
- **Export, import + desktop MCP** — export a SQLite snapshot from Settings or restore one by merge/overwrite; the bundled read-only MCP server lets desktop agents query the ledger
- **Themes & font size** — follow system / auto by time of day / light / dark, adjustable font scale

## Tech

Flutter 3 (Dart), sqflite, and a hand-written input parser. Structure: `lib/parser.dart` (text → entries), `lib/db.dart` (storage), `lib/app_state.dart` (budget & stats), `lib/pages/` (three screens plus search). Tests live in `test/`.

## License

MIT — see [LICENSE](LICENSE).