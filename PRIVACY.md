# 隐私说明

生效日期：2026-12-04

Pocket Book（记账本）是一个本地优先的 Android 记账 App。这份说明讲清楚哪些数据留在手机上、哪些会发给 AI 服务商，以及你可以怎么关掉。

## 1. 账本数据

- 账目、预算、设置和问答历史都存在 App 的私有目录里（SQLite），不需要账号，也不会自动上传到我们的服务器。
- App 已关闭 Android 自动备份（`allowBackup=false`），账本不会被系统备份到云端，也不会随换机迁移。
- 卸载 App 会清空这些数据。换手机或刷机前，请在「设置 → 导出账本」里先导出 SQLite 快照。

## 2. AI 功能（默认关闭）

AI 默认关闭。关闭时，记账、统计、搜索、观察全部在本机完成，不发任何网络请求。

打开后，只有以下情况会把数据发给你选择的服务商：

- **一句话记账的模型理解**：本地规则拿不准时，发送你刚输入的那句话和当前日期，用来解析名称、金额、日期。
- **问账本**：发送你的问题、当天日期，以及模型调用本地工具后得到的查询结果。查询结果可能包括：
  - 某个时间范围的总额、笔数、天数、日均；
  - 与你问题相关的条目名称、金额、日期（最多 20 条）；
  - 花得最多的名称汇总；
  - 当前预算、本月/本周剩余额度。
- **起草记账**：模型只返回待确认草稿；你不点「记上」，不会写入账本。

不会发送：整本账、历史问答、API Key、设备标识、通讯录、位置、照片。App 没有广告、统计 SDK 或崩溃上报 SDK。

## 3. 服务商

AI 请求从手机直接发往你在设置里选择的服务商，Pocket Book 没有中转服务器：

- DeepSeek
- 阿里云百炼（通义）
- Anthropic
- 自定义接口（OpenAI 兼容或 Anthropic 原生协议）

这些服务商如何存储、保留或使用请求数据，以它们各自的隐私政策为准。请只在你信任的服务商上开启 AI。任何网络请求都会让服务商看到你的 IP 地址和请求时间；除此之外，App 不附加设备标识。

自定义接口默认要求 HTTPS。为了方便连本机或局域网网关，`localhost`、`127.0.0.1`、`10.x`、`172.16–31.x`、`192.168.x`、`169.254.x` 允许使用 HTTP；除此之外的明文地址会被拒绝。

## 4. API Key

API Key 通过 Android Keystore 支持的加密存储保存，不写进 SQLite，不会出现在导出的账本快照里，也不会被 App 打印到日志。你可以在设置里随时替换或清除。

## 5. 问答历史

「问账本」最近 8 条问答只存在本机，用来重新打开页面时回看，可在页面里一键清空。

## 6. 导出与导入

导出是你主动发起的：App 把当前账本写成 SQLite 快照，通过系统「另存为」交给你。快照包含账目、预算和问答历史，不包含 API Key。文件一旦被分享、上传或交给其他 App，就不再受本说明保护。

导入时，App 只读打开你选的文件，读取 `entries` 和 `settings` 表，不会执行文件里的写操作。

## 7. 权限

- `INTERNET`：仅用于你开启 AI 后的模型请求。关闭 AI 时不会发起请求。
- 文件选择/保存：通过 Android 系统文件选择器完成，App 只拿到你选中的那一个文件。

## 8. 儿童

Pocket Book 不是面向儿童的产品，也不主动收集儿童个人信息。

## 9. 变更与联系

这份说明更新时会改仓库里的 `PRIVACY.md` 并更新生效日期。问题、疑问或数据相关请求，可以通过 [GitHub Issues](https://github.com/yvgui2004/pocket-book/issues) 或 `1493442405@qq.com` 联系。

---

## English summary

Pocket Book is a local-first Android expense tracker. Your ledger, budget, settings, and Q&A history stay in the app's private storage. Android auto-backup is disabled, and uninstalling the app deletes the data, so export a snapshot before switching phones.

AI is off by default and makes no network requests while off. When enabled, only the sentence being parsed, your question, the current date, and the numbers returned by on-device query tools are sent directly to the provider you choose (DeepSeek, Alibaba Bailian, Anthropic, or a custom endpoint). The full ledger, Q&A history, API keys, and device identifiers are not sent. Draft entries are written only after you confirm them. API keys are stored with Android Keystore-backed secure storage and are excluded from exported snapshots. Custom endpoints must use HTTPS, except for localhost and private LAN addresses. Each provider's own privacy policy governs its handling of requests. There are no ads, analytics, or crash-reporting SDKs.
