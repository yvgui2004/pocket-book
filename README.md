# 记账本 · Pocket Book

[![CI](https://github.com/yvgui2004/pocket-book/actions/workflows/ci.yml/badge.svg)](https://github.com/yvgui2004/pocket-book/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/yvgui2004/pocket-book)](https://github.com/yvgui2004/pocket-book/releases/latest)
[![License](https://img.shields.io/github/license/yvgui2004/pocket-book)](LICENSE)

一句话记账的 Android 记账 App，也带一个懂账本的 AI。输入「炒饭10 奶茶5」回车就记完，首页回答「今天还能花多少」；问「这个月吃饭花了多少」会先在本机查数再回答，说「记一笔 20 元奶茶」会生成草稿，确认后才写入。账本只存在手机本地，模型只拿到问题和本次查到的数字；AI 可关闭，关闭后完全离线。

*Pocket Book — a one-line expense tracker for Android with an AI ledger assistant: ask in plain language, draft entries, and keep the ledger on device.*

<p align="center">
  <a href="https://yvgui2004.github.io/pocket-book/">
    <img src="https://img.shields.io/badge/%E4%B8%BB%E9%A1%B5-%E6%88%AA%E5%9B%BE%E4%B8%8E%E4%B8%8B%E8%BD%BD-B4443C?style=for-the-badge" alt="主页：截图与下载" height="42">
  </a>
  <a href="https://github.com/yvgui2004/pocket-book/releases/latest">
    <img src="https://img.shields.io/badge/%E4%B8%8B%E8%BD%BD-Android%20APK-1F3A5F?style=for-the-badge&logo=android&logoColor=white" alt="下载 Android APK" height="42">
  </a>
  <br>
  <sub>Android 7.0+ · 绝大多数手机选 arm64-v8a，老款 32 位选 armeabi-v7a</sub>
  <br>
  <sub>在线主页：<a href="https://yvgui2004.github.io/pocket-book/">yvgui2004.github.io/pocket-book</a> · 发布页：<a href="https://github.com/yvgui2004/pocket-book/releases">GitHub Releases</a></sub>
</p>

<p align="center">
  <img src="docs/screenshots/overview.png" width="860" alt="今日 / 问账本 / AI 起草 / 账单 / 年历 / 设置">
  <br>
  <sub>截图来自 Android 真机（1260 × 2800），不是设计稿或渲染图。</sub>
</p>

## 账本排版（1.0.23 起）

- **账本排版**：浅色主题换成暖纸色，余额用系统衬线，红色账本边线从标题贯到条目，明细用点线引导
- **观察条常驻**：去掉左侧红线、展开箭头和关闭按钮，只保留标题与说明，和正文共用左边缘
- **对齐修正**：本月 / 本周余额与「余 N 天」、日均共用右边缘；列表合计与明细金额右对齐；日期与星期基线对齐
- **不变的部分**：额度、周 / 月统计和观察规则未改动；保留 48dp 触控目标、系统字号叠加和整页滚动

## 功能

- **一句话批量记账**：空格、中英文逗号、顿号、分号、换行都能分隔；金额写在名称前后都行，纯数字记为「未命名」
- **今日额度**：今日剩余 = 本月剩余 ÷ 本月剩余天数（含今天）− 今日已花；本月、本周两条账本行同时给出剩余、余天数、每日可用和日均
- **落账动效**：记账或删账后，今日余额、本月 / 本周余额和进度条用 960ms 缓出补间；首屏不播，系统关闭动画时直接落定
- **本周额度锁定**：每周的总额度在周首日（每月 1 / 8 / 15 / 22 / 29 日）算一次，周内超支只扣当周，不拖累整月
- **本地观察**：今日页常驻一条观察，提示本周超支、今天超出每日可用、月底按当前速度会花多少、本周比上一个等长窗口多花多少、某样东西比上月同期明显多花；纯本地计算，不联网、不推通知
- **账单日历**：按天显示花费热力（绿 / 黄 / 橙 / 红四档），点某天看明细，可往历史日期补记
- **可选 AI 理解**：默认关闭；句子里有日期、分摊、多笔或长句时，本地规则拿不准才交给模型，结果先出确认卡，确认后才记账
- **问账本**：直接问「这个月吃饭花了多少」「本周还剩多少」，也能说「记一笔 20 元奶茶」生成待确认草稿；模型只拿到问题和本次查到的数字，整本账不上传
- **导出、导入与桌面 MCP**：设置里导出 SQLite 快照，可按合并或覆盖恢复；仓库自带只读 MCP 服务，桌面端 agent 可直接查这份账本
- **主题与字号**：浅色为暖纸色账本排版，深色保持原样；跟随系统 / 按时间自动切换 / 浅色 / 深色，字号与系统字号叠加（封顶 1.6）

## 问账本（需开启 AI）

首页右上角的对话按钮。直接问「这个月吃饭花了多少」「本周还剩多少」，也可以说「记一笔 20 元奶茶」生成待确认草稿。

模型只负责选时间范围、关键词和读数，汇总在本机算；草稿要你点确认才落库，写错还能撤销。最近 8 条问答留在本机，整本账不上传。设置里可以选 DeepSeek、百炼、Anthropic 或自定义接口。

## 深色主题

<p align="center">
  <img src="docs/screenshots/dark.png" width="300" alt="深色主题下的今日页">
</p>

## 安装

Android 7.0 及以上。

1. 到 [Releases](https://github.com/yvgui2004/pocket-book/releases) 下载最新的 APK
2. 绝大多数手机选 `arm64-v8a`，老款 32 位机型选 `armeabi-v7a`
3. 传到手机点击安装，首次会提示「不允许安装未知应用」，按提示允许即可

> **1.0.24 起包名改为 `io.github.yvgui2004.pocketbook`，并改用独立签名。** 从 1.0.23 升级请先在设置里「导出账本」，再卸载旧版安装新版；直接覆盖会提示包名或签名不一致。

> **1.0.7–1.0.23 的老用户**：这些版本没有「导出账本」（1.0.20 才加入），需先用仓库里的
> [1.0.23 升级桥梁](bridge/README.md) 原地升级并导出账本，再导入新版。该桥梁 APK 标记为
> **严格不能修改**，请勿重新构建或重签名。

自己编译：

```bash
flutter pub get
flutter build apk --release --split-per-abi
```

> 数据存在手机本地 SQLite，卸载即清空；换手机前请先在设置里「导出账本」。

## 额度怎么算

本周以每月 1 / 8 / 15 / 22 / 29 日为起点切段，月底不足 7 天也算一段：

```
本月每日可用 = 本月剩余预算 ÷ 本月剩余天数（含今天）
本周总预算   = 周首日当天的本月每日可用 × 本周天数   ← 只在周首日算一次
本周每日可用 = 本周剩余预算 ÷ 本周剩余天数（含今天）
```

周首日三项额度相等；周中前两天花超了，本周每日可用会比本月每日可用跌得更快。前面几周省下的钱会自动摊到后面几周。

## 技术

Flutter 3.50（最低 3.47，见 `.fvmrc`）+ `material_ui` + sqflite，输入解析器自己写。

```
lib/
├── main.dart          入口、主题模式
├── parser.dart        一句话输入解析
├── app_state.dart     预算、当日 / 本周 / 本月统计
├── insights.dart      本地观察规则
├── db.dart            sqflite 存取
├── export.dart        导出 SQLite 快照
├── import.dart        从快照合并或覆盖
├── agent/             可选 AI：输入触发、工具、Key 存储
├── pages/             今日 / 账单 / 搜索 / 问账本 / 设置
└── widgets/           确认卡、草稿编辑、观察条
```

桌面侧只读 MCP 服务在 `mcp/ledger_mcp.py`，只用 Python 标准库。

```bash
flutter test --coverage             # 全部 Flutter 用例 + lcov
python mcp/test_ledger_mcp.py       # 12 个 MCP 用例
```

CI 在 Flutter 3.50.1 上跑格式检查、分析、测试、覆盖率，并构建 release APK。没有 `android/key.properties` 时构建会退回 debug 签名，仅用于验证。

## 可选 AI

默认关闭，关闭时完全离线。打开方式：设置 → AI 理解 → 选服务商（DeepSeek / 百炼 / Anthropic / 自定义），填接口地址、模型和 API Key。Key 存在 Android Keystore，不写进 SQLite。

只有本地正则拿不准时才调用模型，返回的 JSON 会先整体校验，坏一条就整包丢弃。问账本只允许模型调用本地工具取数或生成草稿，不能改账、删账，也不能跳过确认。

## 隐私

账本只存在本机，Android 自动备份已关闭；AI 关闭时不发任何请求。打开 AI 后，只有你的问题、当天日期和本次查询到的数字会直接发给你选的服务商；API Key 存在 Android Keystore，不写进账本，也不在导出的快照里。自定义接口默认强制 HTTPS，只有 localhost 和局域网地址允许 HTTP。完整说明见 [PRIVACY.md](PRIVACY.md)。

## License

MIT — 见 [LICENSE](LICENSE)。
