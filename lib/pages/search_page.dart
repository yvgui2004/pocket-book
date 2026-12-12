import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';

/// 搜索结果的一组（日期 + 当天合计）。
class _DayGroup {
  final DateTime day;
  final double total;
  const _DayGroup(this.day, this.total);
}

class _Thumb {
  final bool show;
  final double top;
  final double height;
  final bool idle;
  const _Thumb({
    required this.show,
    required this.top,
    required this.height,
    required this.idle,
  });
  static const hidden = _Thumb(show: false, top: 0, height: 0, idle: true);
}

class SearchPage extends StatefulWidget {
  final AppState app;
  const SearchPage({super.key, required this.app});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _thumb = ValueNotifier<_Thumb>(_Thumb.hidden);
  Timer? _scrollTimer;
  bool _scrolling = false;
  String _scope = 'all';

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onQueryChanged);
    _focus.addListener(() => setState(() {}));
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollTimer?.cancel();
    _controller.removeListener(_onQueryChanged);
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    _thumb.dispose();
    super.dispose();
  }

  void _onQueryChanged() => setState(() {});

  void _onScroll() {
    if (!_scroll.hasClients) return;
    _scrolling = true;
    _syncThumb(_scroll.position);
    _scrollTimer?.cancel();
    _scrollTimer = Timer(const Duration(milliseconds: 700), () {
      _scrolling = false;
      if (_scroll.hasClients) _syncThumb(_scroll.position);
    });
  }

  void _syncThumb(ScrollMetrics m) {
    final max = m.maxScrollExtent;
    if (max <= 8 || m.viewportDimension <= 0) {
      if (_thumb.value.show) _thumb.value = _Thumb.hidden;
      return;
    }
    final h =
        (m.viewportDimension *
                m.viewportDimension /
                (m.viewportDimension + max))
            .clamp(26.0, 96.0);
    final top = (m.pixels / max) * (m.viewportDimension - h);
    _thumb.value = _Thumb(show: true, top: top, height: h, idle: !_scrolling);
  }

  void _setScope(String s) {
    setState(() => _scope = s);
    _focus.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 6 + bottomSafeInset(context)),
          child: ListenableBuilder(
            listenable: widget.app,
            builder: (context, _) {
              final q = _controller.text.trim();
              final results = widget.app.searchEntries(q, scope: _scope);
              final total = results.fold(0.0, (s, e) => s + e.amount);
              return Column(
                children: [
                  _header(c),
                  const SizedBox(height: 8),
                  _chips(c),
                  const SizedBox(height: 8),
                  if (q.isNotEmpty) ...[
                    _summaryRow(c, results.length, total),
                    const SizedBox(height: 2),
                  ],
                  Expanded(
                    child: q.isEmpty
                        ? _emptyHint(c)
                        : results.isEmpty
                        ? _noResult(c, q)
                        : _resultList(
                            c,
                            results,
                            AppState.parseTerms(q)
                                .where(AppState.isNameTerm)
                                .toList(),
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ---------- 顶部：返回 + 搜索框 ----------
  Widget _header(AppColors c) {
    final focused = _focus.hasFocus;
    final hasText = _controller.text.isNotEmpty;
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: Icon(Icons.chevron_left_rounded, size: 24, color: c.sub),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: SizedBox(
              height: 36,
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                autofocus: true,
                textInputAction: TextInputAction.search,
                style: TextStyle(fontSize: 13, color: c.text),
                textAlignVertical: TextAlignVertical.center,
                decoration: InputDecoration(
                  hintText: '名称、金额、日期',
                  hintStyle: TextStyle(fontSize: 13, color: c.sub),
                  filled: true,
                  fillColor: c.surface,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  prefixIcon: Padding(
                    padding: const EdgeInsets.only(left: 4, right: 2),
                    child: Icon(Icons.search_rounded, size: 15, color: c.sub),
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                  suffixIcon: hasText
                      ? GestureDetector(
                          onTap: () {
                            _controller.clear();
                            _focus.requestFocus();
                          },
                          child: Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Icon(
                              Icons.close_rounded,
                              size: 15,
                              color: c.sub,
                            ),
                          ),
                        )
                      : null,
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: c.line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: c.line),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: focused ? c.accent : c.line,
                      width: focused ? 1.2 : 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chips(AppColors c) {
    Widget chip(String label, String value) {
      final active = _scope == value;
      return GestureDetector(
        onTap: () => _setScope(value),
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? c.accentSoft : c.surface,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: active ? c.accentSoft : c.line),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? c.accent : c.sub,
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        chip('全部', 'all'),
        const SizedBox(width: 6),
        chip('本月', 'month'),
        const SizedBox(width: 6),
        chip('今年', 'year'),
      ],
    );
  }

  Widget _summaryRow(AppColors c, int count, double total) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('共 $count 笔', style: TextStyle(fontSize: 11, color: c.sub)),
          Text(
            '合计 ${money(total)}',
            style: TextStyle(
              fontSize: 11,
              color: c.sub,
              fontFeatures: tabularFigures,
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyHint(AppColors c) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_rounded, size: 30, color: c.sub),
          const SizedBox(height: 8),
          Text('输入关键词开始搜索', style: TextStyle(fontSize: 12, color: c.sub)),
          const SizedBox(height: 4),
          Text(
            '金额 12.5 · 日期 11-20 或 11月20日',
            style: TextStyle(fontSize: 11, color: c.sub),
          ),
        ],
      ),
    );
  }

  Widget _noResult(AppColors c, String q) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off_rounded, size: 30, color: c.sub),
          const SizedBox(height: 8),
          Text(
            '没有找到「$q」',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: c.text),
          ),
          const SizedBox(height: 4),
          Text('换个关键词，或调整筛选范围', style: TextStyle(fontSize: 11, color: c.sub)),
        ],
      ),
    );
  }

  // ---------- 结果列表 ----------
  Widget _resultList(AppColors c, List<Entry> entries, List<String> terms) {
    final rows = <Object>[];
    var i = 0;
    while (i < entries.length) {
      final day = entries[i].date;
      var dayTotal = 0.0;
      final group = <Entry>[];
      while (i < entries.length && _sameDay(entries[i].date, day)) {
        group.add(entries[i]);
        dayTotal += entries[i].amount;
        i++;
      }
      rows.add(_DayGroup(day, dayTotal));
      rows.addAll(group);
    }

    return LayoutBuilder(
      builder: (context, cons) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_scroll.hasClients) return;
          _syncThumb(_scroll.position);
        });
        return Stack(
          children: [
            NotificationListener<ScrollMetricsNotification>(
              onNotification: (n) {
                _syncThumb(n.metrics);
                return false;
              },
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.only(right: 6),
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final row = rows[i];
                  if (row is _DayGroup) return _dayHeader(c, row);
                  return _entryRow(c, row as Entry, terms);
                },
              ),
            ),
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: ValueListenableBuilder<_Thumb>(
                  valueListenable: _thumb,
                  builder: (context, t, _) {
                    return AnimatedOpacity(
                      opacity: t.show ? (t.idle ? 0.22 : 0.5) : 0,
                      duration: const Duration(milliseconds: 160),
                      child: Align(
                        alignment: Alignment.topRight,
                        child: Padding(
                          padding: EdgeInsets.only(top: t.top),
                          child: Container(
                            width: 3,
                            height: t.height,
                            decoration: BoxDecoration(
                              color: c.sub,
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _dayHeader(AppColors c, _DayGroup g) {
    return SizedBox(
      height: 30,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${g.day.month}月${g.day.day}日 周${weekdayName(g.day)}',
            style: TextStyle(fontSize: 11, color: c.sub),
          ),
          const Spacer(),
          Text(
            money(g.total),
            style: TextStyle(
              fontSize: 11,
              color: c.sub,
              fontFeatures: tabularFigures,
            ),
          ),
        ],
      ),
    );
  }

  Widget _entryRow(AppColors c, Entry e, List<String> terms) {
    return Dismissible(
      key: ValueKey(e.id ?? e),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 14),
        decoration: BoxDecoration(
          color: c.warn,
          borderRadius: BorderRadius.circular(7),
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
      confirmDismiss: (_) async {
        if (e.id == null) return false;
        try {
          await widget.app.deleteEntry(e.id!);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('已删除 ${e.name} ${money(e.amount)}'),
                duration: const Duration(milliseconds: 1600),
              ),
            );
          }
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('删除失败，请再试一次')));
          }
        }
        // AppState 只在持久化成功后重建列表，这里不再让 Dismissible 抢先删 UI。
        return false;
      },
      child: InkWell(
        onTap: () => Navigator.pop(context, e.date),
        child: SizedBox(
          height: 36,
          child: Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(fontSize: 13, color: c.text),
                    children: _highlight(e.name, terms, c),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                money(e.amount),
                style: TextStyle(
                  fontSize: 13,
                  color: c.text,
                  fontFeatures: tabularFigures,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<TextSpan> _highlight(String name, List<String> terms, AppColors c) {
    final lower = name.toLowerCase();
    final ranges = <List<int>>[];
    for (final t in terms) {
      var start = 0;
      while (true) {
        final idx = lower.indexOf(t, start);
        if (idx < 0) break;
        ranges.add([idx, idx + t.length]);
        start = idx + t.length;
      }
    }
    final spans = <TextSpan>[];
    if (ranges.isEmpty) return [TextSpan(text: name)];
    ranges.sort((a, b) => a[0].compareTo(b[0]));
    final merged = <List<int>>[];
    for (final r in ranges) {
      if (merged.isNotEmpty && r[0] <= merged.last[1]) {
        merged.last[1] = math.max(merged.last[1], r[1]);
      } else {
        merged.add(List.of(r));
      }
    }
    var cursor = 0;
    for (final r in merged) {
      if (r[0] > cursor) {
        spans.add(TextSpan(text: name.substring(cursor, r[0])));
      }
      spans.add(
        TextSpan(
          text: name.substring(r[0], r[1]),
          style: TextStyle(
            color: c.accent,
            backgroundColor: c.accentSoft,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      cursor = r[1];
    }
    if (cursor < name.length) spans.add(TextSpan(text: name.substring(cursor)));
    return spans;
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
