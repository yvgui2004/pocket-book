import 'package:material_ui/material_ui.dart';

import '../agent/ai_client.dart';
import '../agent/ai_parser.dart';
import '../agent/ask_agent.dart';
import '../agent/key_store.dart';
import '../agent/trigger.dart';
import '../app_state.dart';
import '../insights.dart';
import '../models.dart';
import '../parser.dart';
import '../route_observer.dart';
import '../theme.dart';
import '../widgets/ai_entry_mark.dart';
import '../widgets/animated_ledger.dart';
import '../widgets/draft_confirm_card.dart';
import '../widgets/insight_banner.dart';
import 'ask_page.dart';
import 'bills_page.dart';
import 'search_page.dart';
import 'settings_page.dart';

/// 明细行右侧留给删除按钮的宽度：2dp 间隔 + 48dp 触控目标。
const _entryTrailingWidth = 50.0;

class TodayPage extends StatefulWidget {
  final AppState app;

  /// 测试时注入；为空时走真实网络与系统 Keystore。
  final AiParser? aiParser;
  final KeyStore? keyStore;
  final AskAgent? askAgent;

  const TodayPage({
    super.key,
    required this.app,
    this.aiParser,
    this.keyStore,
    this.askAgent,
  });

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> with RouteAware {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  List<ParseItem> _parsed = [];

  late final AiClient _aiClient = AiClient();
  KeyStore? _ownKeyStore;
  KeyStore get _keys => widget.keyStore ?? (_ownKeyStore ??= SecureKeyStore());

  bool _busy = false;
  bool _committing = false;
  bool _confirming = false;
  List<DraftEntry> _drafts = [];
  int _aiSeq = 0;
  PageRoute<dynamic>? _route;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _route) {
      if (_route != null) appRouteObserver.unsubscribe(this);
      _route = route;
      appRouteObserver.subscribe(this, route);
    }
  }

  /// 打开二级页面时先收掉输入框焦点。
  ///
  /// 否则从搜索、问账本等页面返回时，焦点会被恢复到输入框，
  /// 输入法跟着自己弹出来。
  @override
  void didPushNext() => _focus.unfocus();

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _controller.removeListener(_onChanged);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged() {
    final text = _controller.text.trim();
    setState(() {
      _parsed = text.isEmpty ? [] : parseInput(text);
      if (_confirming) {
        _confirming = false;
        _drafts = [];
      }
    });
  }

  bool get _allOk => _parsed.isNotEmpty && _parsed.every((p) => p.ok);

  Future<void> _submit() async {
    if (_busy || _committing || _confirming) return;
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    if (!widget.app.aiEnabled) {
      await _commitRegex();
      return;
    }

    final decision = shouldUseAi(text, _parsed);
    if (!decision.needed && _allOk) {
      await _commitRegex();
      return;
    }
    await _runAi(text);
  }

  Future<void> _commitRegex() async {
    if (!_allOk) return;
    await _commit(() => widget.app.addEntries(_parsed));
  }

  Future<void> _commitDrafts(List<DraftEntry> drafts) async {
    if (drafts.isEmpty) return;
    await _commit(() => widget.app.addDrafts(drafts));
  }

  Future<void> _commit(Future<void> Function() write) async {
    if (_committing) return;
    setState(() => _committing = true);
    try {
      await write();
      _clearInput();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('记账失败，请再试一次')));
      }
    } finally {
      if (mounted) setState(() => _committing = false);
    }
  }

  void _clearInput() {
    _controller.clear();
    _focus.unfocus();
    if (mounted) {
      setState(() {
        _parsed = [];
        _drafts = [];
        _confirming = false;
      });
    }
  }

  Future<AiParser> _buildParser() async {
    final key = await _keys.read();
    if (key == null) {
      throw const AiConfigException('还没配置 API Key');
    }
    return CloudAiParser(
      client: _aiClient,
      config: widget.app.aiConfig,
      apiKey: key,
    );
  }

  Future<void> _runAi(String text) async {
    if (_busy) return;
    final seq = ++_aiSeq;
    setState(() {
      _busy = true;
      _confirming = false;
      _drafts = [];
    });
    try {
      final parser = widget.aiParser ?? await _buildParser();
      final drafts = await parser.parse(text, today: widget.app.today);
      if (!mounted || seq != _aiSeq) return;
      if (_controller.text.trim() != text) return;

      // 本地解析本来就对、模型结果也一样，就不再多一步确认。
      if (_allOk && _sameAsRegex(drafts)) {
        await _commitDrafts(drafts);
        return;
      }
      setState(() {
        _drafts = drafts;
        _confirming = true;
      });
    } on AiConfigException catch (e) {
      if (!mounted || seq != _aiSeq) return;
      await _aiFailed(e.message, allowFallback: false);
    } on AiParseException catch (e) {
      if (!mounted || seq != _aiSeq) return;
      await _aiFailed(e.message);
    } on AiException catch (e) {
      if (!mounted || seq != _aiSeq) return;
      await _aiFailed(e.message);
    } catch (_) {
      if (!mounted || seq != _aiSeq) return;
      await _aiFailed('AI 解析失败');
    } finally {
      if (mounted && seq == _aiSeq) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _aiFailed(String message, {bool allowFallback = true}) async {
    if (!mounted) return;
    final canFallback = allowFallback && _allOk;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(canFallback ? '$message，已按本地规则记上' : '$message，请检查后重试'),
        duration: const Duration(milliseconds: 2200),
      ),
    );
    if (canFallback) await _commitRegex();
  }

  bool _sameAsRegex(List<DraftEntry> drafts) {
    final ok = _parsed.where((p) => p.ok).toList();
    if (ok.length != drafts.length) return false;
    for (var i = 0; i < ok.length; i++) {
      if (ok[i].name != drafts[i].name) return false;
      if ((ok[i].amount - drafts[i].amount).abs() > 0.005) return false;
      if (!widget.app.sameDay(drafts[i].date, widget.app.today)) return false;
    }
    return true;
  }

  Future<void> _editDraft(int index) async {
    if (_committing || index < 0 || index >= _drafts.length) return;
    final edited = await DraftEditDialog.show(context, _drafts[index]);
    if (edited != null && mounted && !_committing && index < _drafts.length) {
      setState(() => _drafts[index] = edited);
    }
  }

  void _deleteDraft(int index) {
    if (_committing || index < 0 || index >= _drafts.length) return;
    setState(() {
      _drafts.removeAt(index);
      if (_drafts.isEmpty) _confirming = false;
    });
  }

  void _cancelConfirm() {
    if (_committing) return;
    setState(() {
      _confirming = false;
      _drafts = [];
    });
  }

  void _openAsk() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AskPage(
          app: widget.app,
          keyStore: widget.keyStore,
          agent: widget.askAgent,
        ),
      ),
    );
  }

  Future<void> _openSearch() async {
    final date = await Navigator.push<DateTime>(
      context,
      MaterialPageRoute(builder: (_) => SearchPage(app: widget.app)),
    );
    if (date != null && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => BillsPage(app: widget.app, initialDate: date),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: widget.app,
          builder: (context, _) {
            final app = widget.app;
            final insights = buildInsights(app);
            final items = app.todayEntries.reversed.toList();
            final recordDays = _recordDays(app);
            final emptyTitle = app.entries.isEmpty
                ? '记几笔后开始观察'
                : recordDays < 3
                ? '数据还少，先记几天'
                : '本月开销平稳';
            final emptyDetail = app.entries.isEmpty
                ? '本地计算 · 不联网'
                : recordDays < 3
                ? '攒够 3 天再比较 · 本地计算'
                : '暂无需要提醒的变化 · 本地计算';
            return Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                4,
                16,
                6 + bottomSafeInset(context),
              ),
              child: Column(
                children: [
                  Expanded(
                    child: Stack(
                      children: [
                        // 账本装订边：钉在首页左侧，不随列表滚动。
                        Positioned(
                          left: 1,
                          top: 58,
                          bottom: 0,
                          child: Container(
                            key: const Key('today-binding'),
                            width: 1,
                            color: c.warn.withValues(
                              alpha: c.isDark ? 0.22 : 0.28,
                            ),
                          ),
                        ),
                        SingleChildScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _header(c, app),
                                const SizedBox(height: 4),
                                _ledgerHero(c, app),
                                _ledgerRule(c),
                                _ledgerBudgets(c, app),
                                const SizedBox(height: 10),
                                InsightBanner(
                                  insights: insights,
                                  emptyTitle: emptyTitle,
                                  emptyDetail: emptyDetail,
                                ),
                                _listHeader(c, app),
                                if (items.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 36,
                                    ),
                                    child: _emptyToday(c),
                                  )
                                else
                                  ...items.map((e) => _entryTile(c, app, e)),
                                const SizedBox(height: 12),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_busy)
                    _aiBusyBar(c)
                  else if (_confirming)
                    DraftConfirmCard(
                      drafts: _drafts,
                      busy: _committing,
                      onEdit: _editDraft,
                      onDelete: _deleteDraft,
                      onCancel: _cancelConfirm,
                      onConfirm: () => _commitDrafts(_drafts),
                    )
                  else if (_parsed.isNotEmpty)
                    _parsePreview(c, app),
                  _inputBar(c, app),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _header(AppColors c, AppState app) {
    final today = app.today;
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '${today.month}月${today.day}日',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '周${weekdayName(today)}',
                    style: TextStyle(fontSize: 12.5, color: c.sub),
                  ),
                ],
              ),
            ),
          ),
          AiEntryMark(colors: c, onTap: _openAsk),
          _iconBtn(c, Icons.search_rounded, '搜索', _openSearch),
          _iconBtn(c, Icons.list_alt_rounded, '账单', () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => BillsPage(app: app)),
            );
          }),
          _iconBtn(c, Icons.tune_rounded, '设置', () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SettingsPage(app: app)),
            );
          }),
        ],
      ),
    );
  }

  Widget _iconBtn(AppColors c, IconData icon, String tip, VoidCallback onTap) {
    return IconButton(
      onPressed: onTap,
      tooltip: tip,
      icon: Icon(icon, size: 20, color: c.sub),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const Size(48, 48),
        padding: EdgeInsets.zero,
      ),
    );
  }

  Widget _ledgerHero(AppColors c, AppState app) {
    final daily = app.daily;
    return AnimatedLedgerValue<HeroLedgerValues>(
      value: HeroLedgerValues(
        todayLeft: app.todayLeft,
        todayTotal: app.todayTotal,
        allowance: daily > 0 ? daily : 0.0,
        usedPct: daily > 0 ? app.todayTotal / daily * 100 : null,
      ),
      lerp: HeroLedgerValues.lerp,
      builder: (context, v) {
        final over = v.todayLeft < 0;
        final usedPct = v.usedPct?.round();
        final percentText = usedPct == null
            ? ' · 额度已超'
            : usedPct > 999
            ? ' · 已远超额度'
            : ' · 已用 $usedPct%';
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                over ? '今日超支' : '今日还能花',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.6,
                  color: c.sub,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  money(over ? -v.todayLeft : v.todayLeft),
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: ledgerSerif,
                    fontSize: 54,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -2,
                    height: 1.05,
                    color: over ? c.warn : c.text,
                    fontFeatures: tabularFigures,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text.rich(
                TextSpan(
                  style: TextStyle(
                    fontSize: 11,
                    color: c.sub,
                    height: 1.45,
                    fontFeatures: tabularFigures,
                  ),
                  children: [
                    const TextSpan(text: '已花 '),
                    TextSpan(
                      text: money(v.todayTotal),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: over ? c.warn : c.text,
                      ),
                    ),
                    const TextSpan(text: ' · 今日额度 '),
                    TextSpan(
                      text: money(v.allowance),
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        color: c.text,
                      ),
                    ),
                    TextSpan(text: percentText),
                  ],
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _ledgerRule(AppColors c) {
    return Container(
      height: 1,
      margin: const EdgeInsets.only(top: 12, bottom: 4),
      color: c.text.withValues(alpha: 0.42),
    );
  }

  Widget _ledgerBudgets(AppColors c, AppState app) {
    return Column(
      children: [
        _ledgerBudgetRow(
          c,
          label: '本月',
          spent: app.monthTotal,
          budget: app.budget,
          remain: app.remain,
          daysLeft: app.daysLeft,
          daily: app.daily,
          avg: app.monthAvg,
          spentLabel: '已花',
          dailyLabel: '每日可用',
        ),
        Container(height: 1, color: c.line),
        _ledgerBudgetRow(
          c,
          label: '本周',
          spent: app.weekTotal,
          budget: app.weekAvailableBase,
          remain: app.weekRemain,
          daysLeft: app.weekDaysLeft,
          daily: app.weekDaily,
          avg: app.weekAvg,
          spentLabel: '本周已花',
          dailyLabel: '本周每日可用',
        ),
        Container(height: 1, color: c.line),
      ],
    );
  }

  Widget _ledgerBudgetRow(
    AppColors c, {
    required String label,
    required double spent,
    required double budget,
    required double remain,
    required int daysLeft,
    required double daily,
    required double avg,
    required String spentLabel,
    required String dailyLabel,
  }) {
    final pct = budget <= 0
        ? (spent > 0 ? 1.0 : 0.0)
        : (spent / budget).clamp(0.0, 1.0);
    return AnimatedLedgerValue<BudgetLedgerValues>(
      value: BudgetLedgerValues(
        remain: remain,
        spent: spent,
        pct: pct,
        daily: daily,
        avg: avg,
      ),
      lerp: BudgetLedgerValues.lerp,
      builder: (context, v) {
        final over = v.remain < 0;
        return Padding(
          padding: const EdgeInsets.only(top: 9, bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.2,
                      color: c.sub,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            over ? '超支' : '余',
                            style: TextStyle(
                              fontSize: 9.5,
                              letterSpacing: 0.6,
                              color: over ? c.warn : c.sub,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            money(over ? -v.remain : v.remain),
                            style: TextStyle(
                              fontFamily: ledgerSerif,
                              fontSize: 22,
                              letterSpacing: -0.4,
                              height: 1.1,
                              color: over ? c.warn : c.text,
                              fontFeatures: tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              LinearProgressIndicator(
                value: v.pct,
                minHeight: 3,
                backgroundColor: c.isDark ? c.line : const Color(0xFFE5DECF),
                valueColor: AlwaysStoppedAnimation(over ? c.warn : c.text),
              ),
              _metaRow(
                c,
                '$spentLabel ${money(v.spent)} / ${money(budget)}',
                '余 $daysLeft 天',
              ),
              _metaRow(
                c,
                '$dailyLabel ${money(v.daily)}',
                '日均 ${money(v.avg)}',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _metaRow(AppColors c, String left, String right) {
    final style = TextStyle(
      fontSize: 10,
      color: c.sub,
      height: 1.5,
      fontFeatures: tabularFigures,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        runSpacing: 1,
        children: [
          Text(left, style: style),
          Text(right, style: style),
        ],
      ),
    );
  }

  Widget _listHeader(AppColors c, AppState app) {
    final count = app.todayEntries.length;
    return Padding(
      padding: const EdgeInsets.only(top: 11, bottom: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '今天 · $count 笔',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10, letterSpacing: 0.3, color: c.sub),
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(right: _entryTrailingWidth),
            child: Text(
              money(app.todayTotal),
              style: TextStyle(
                fontSize: 10,
                color: c.sub,
                fontFeatures: tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyToday(AppColors c) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('今天还没有记录', style: TextStyle(fontSize: 14, color: c.sub)),
          const SizedBox(height: 4),
          Text(
            '在下方输入「炒饭10 奶茶5」开始',
            style: TextStyle(fontSize: 12, color: c.sub),
          ),
        ],
      ),
    );
  }

  Future<bool> _deleteEntry(AppState app, int id) async {
    try {
      await app.deleteEntry(id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('删除失败，请再试一次')));
      }
    }
    return false;
  }

  Widget _entryTile(AppColors c, AppState app, Entry e) {
    return Dismissible(
      key: ObjectKey(e),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 14),
        decoration: BoxDecoration(
          color: c.warn,
          borderRadius: BorderRadius.circular(4),
        ),
        child: const Text(
          '删除',
          style: TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      confirmDismiss: (_) async =>
          e.id == null ? false : _deleteEntry(app, e.id!),
      child: SizedBox(
        height: 48,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Row(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.32,
                  ),
                  child: Text(
                    e.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: c.text),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: _DottedLeader(color: c.sub.withValues(alpha: 0.35)),
                  ),
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.38,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      money(e.amount),
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: ledgerSerif,
                        fontSize: 13,
                        color: c.text,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                IconButton(
                  onPressed: e.id == null
                      ? null
                      : () => _deleteEntry(app, e.id!),
                  tooltip: '删除这条记录',
                  icon: Icon(Icons.close_rounded, size: 14, color: c.sub),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _parsePreview(AppColors c, AppState app) {
    final add = _parsed.fold(0.0, (s, p) => s + (p.ok ? p.amount : 0));
    final after = app.daily - app.todayTotal - add;
    final needsAi =
        app.aiEnabled && shouldUseAi(_controller.text.trim(), _parsed).needed;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ..._parsed.map(
            (p) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: p.ok ? c.accentSoft : c.warnSoft,
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                p.ok ? '${p.name} ${money(p.amount)}' : '${p.name} 无法识别',
                style: TextStyle(
                  fontSize: 12,
                  color: p.ok ? c.accentStrong : c.warn,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          if (needsAi)
            Text(
              '本地规则拿不准，点「AI 试试」',
              style: TextStyle(fontSize: 12, color: c.sub),
            )
          else if (_allOk)
            Text(
              after >= 0
                  ? '记上后今日还剩 ${money(after)}'
                  : '记上后今日超支 ${money(-after)}',
              style: TextStyle(
                fontSize: 12,
                color: after >= 0 ? c.sub : c.warn,
                fontFeatures: tabularFigures,
              ),
            ),
        ],
      ),
    );
  }

  Widget _aiBusyBar(AppColors c) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 1.8, color: c.accent),
          ),
          const SizedBox(width: 8),
          Text('AI 正在理解这句话…', style: TextStyle(fontSize: 12, color: c.sub)),
        ],
      ),
    );
  }

  Widget _inputBar(AppColors c, AppState app) {
    final text = _controller.text.trim();
    final hasText = text.isNotEmpty;
    final canSubmit =
        !_busy &&
        !_committing &&
        !_confirming &&
        hasText &&
        (_allOk || app.aiEnabled);
    final needsAi =
        app.aiEnabled &&
        !_confirming &&
        hasText &&
        shouldUseAi(text, _parsed).needed;
    final label = _busy
        ? '理解中'
        : needsAi
        ? 'AI 试试'
        : '记上';
    final actionBg = c.isDark ? c.accentStrong : c.text;
    final actionFg = c.bg;
    final fieldLine = c.isDark ? c.line : const Color(0xFFCFC5B2);
    return Padding(
      // 解析预览等兄弟节点会按需插到输入栏前面；用固定 Key 保住
      // 输入框的 Element，否则每敲一个字输入栏都被重建，输入法会收起。
      key: const ValueKey('today-input-bar'),
      padding: const EdgeInsets.only(left: 16),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 48,
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                style: TextStyle(fontSize: 13, color: c.text),
                textAlignVertical: TextAlignVertical.center,
                decoration: InputDecoration(
                  hintText: '炒饭10 奶茶5',
                  hintStyle: TextStyle(fontSize: 13, color: c.sub),
                  isDense: true,
                  filled: false,
                  contentPadding: const EdgeInsets.only(top: 12, bottom: 11),
                  border: UnderlineInputBorder(
                    borderSide: BorderSide(color: fieldLine),
                  ),
                  enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: fieldLine),
                  ),
                  focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: c.accent, width: 1.4),
                  ),
                ),
              ),
            ),
          ),
          if (app.aiEnabled) ...[
            const SizedBox(width: 2),
            SizedBox(
              width: 48,
              height: 48,
              child: IconButton(
                onPressed: _busy || _committing || !hasText || _confirming
                    ? null
                    : () => _runAi(_controller.text.trim()),
                padding: EdgeInsets.zero,
                tooltip: 'AI 解析',
                icon: Icon(
                  Icons.auto_awesome_rounded,
                  size: 20,
                  color: _busy || !hasText ? c.sub : c.accent,
                ),
              ),
            ),
          ],
          const SizedBox(width: 6),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: canSubmit ? _submit : null,
              style: FilledButton.styleFrom(
                backgroundColor: actionBg,
                foregroundColor: actionFg,
                disabledBackgroundColor: c.line,
                disabledForegroundColor: c.sub,
                padding: const EdgeInsets.symmetric(horizontal: 15),
                minimumSize: const Size(64, 48),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: canSubmit ? actionFg : c.sub,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  int _recordDays(AppState app) {
    final days = <int>{};
    for (final e in app.entries) {
      days.add(e.date.year * 10000 + e.date.month * 100 + e.date.day);
    }
    return days.length;
  }
}

/// 账本明细里的点线引导：名称和金额之间的一排小点。
class _DottedLeader extends StatelessWidget {
  final Color color;

  const _DottedLeader({required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DotPainter(color),
      child: const SizedBox(height: 1),
    );
  }
}

class _DotPainter extends CustomPainter {
  final Color color;

  const _DotPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (double x = 0; x < size.width; x += 4) {
      canvas.drawCircle(Offset(x, size.height / 2), 0.7, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DotPainter oldDelegate) =>
      oldDelegate.color != color;
}
