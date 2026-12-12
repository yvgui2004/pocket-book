import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'agent/ai_config.dart';
import 'amount.dart';
import 'db.dart';
import 'models.dart';

class AppState extends ChangeNotifier {
  final DateTime Function() _clock;

  /// 测试时替换落库实现；正常运行时走 sqflite。
  final Future<Entry> Function(Entry)? _insert;

  /// 测试时替换删除实现；正常运行时走 sqflite。
  final Future<void> Function(int)? _delete;

  /// 测试时替换覆盖导入实现；正常运行时走 sqflite。
  final Future<List<Entry>> Function(List<Entry>)? _replace;

  /// 测试时替换设置写入；正常运行时走 sqflite。
  final Future<void> Function(String key, String value)? _save;

  /// [clock] 仅用于测试固定「今天」，正常运行时取系统时间。
  AppState({
    DateTime Function()? clock,
    Future<Entry> Function(Entry)? insert,
    Future<void> Function(int)? deleteEntry,
    Future<List<Entry>> Function(List<Entry>)? replace,
    Future<void> Function(String key, String value)? saveSetting,
  }) : _clock = clock ?? DateTime.now,
       // 命名参数不能以下划线开头，这里用不了 initializing formal。
       // ignore: prefer_initializing_formals
       _insert = insert,
       // ignore: prefer_initializing_formals
       _delete = deleteEntry,
       // ignore: prefer_initializing_formals
       _replace = replace,
       // ignore: prefer_initializing_formals
       _save = saveSetting;

  List<Entry> entries = [];
  double budget = 1200;
  String themeMode = 'auto'; // auto | system | light | dark
  int dayStartHour = 7;
  int nightStartHour = 19;
  double fontScale = 1.0;
  bool loaded = false;

  /// 问账本最近几条问答，最新在前，最多 8 条。
  List<AskRecord> askHistory = [];

  // AI 输入理解：默认关闭，关闭时 App 行为与老版本完全一致。
  bool aiEnabled = false;
  String aiProvider = 'deepseek';
  String aiBaseUrl = AiConfig.deepseek.baseUrl;
  String aiModel = AiConfig.deepseek.model;

  AiConfig get aiConfig =>
      AiConfig(provider: aiProvider, baseUrl: aiBaseUrl, model: aiModel);

  Future<void> load() async {
    entries = await DB.loadEntries();
    final s = await DB.loadSettings();
    budget = parseAmount(s['budget'] ?? '') ?? 1200;
    themeMode = s['themeMode'] ?? 'auto';
    dayStartHour = int.tryParse(s['dayStartHour'] ?? '') ?? 7;
    nightStartHour = int.tryParse(s['nightStartHour'] ?? '') ?? 19;
    fontScale = double.tryParse(s['fontScale'] ?? '') ?? 1.0;
    aiEnabled = s['aiEnabled'] == '1';
    aiProvider = s['aiProvider'] ?? 'deepseek';
    aiBaseUrl = s['aiBaseUrl'] ?? AiConfig.deepseek.baseUrl;
    aiModel = s['aiModel'] ?? AiConfig.deepseek.model;
    askHistory = _parseAskHistory(s['askHistory']);
    loaded = true;
    notifyListeners();
  }

  static List<AskRecord> _parseAskHistory(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final data = jsonDecode(raw);
      if (data is! List) return [];
      return [
        for (final item in data)
          if (item is Map)
            AskRecord.fromMap(item.map((k, v) => MapEntry('$k', v))),
      ].take(8).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> addAskRecord(AskRecord record) async {
    askHistory.removeWhere((r) => r.question == record.question);
    askHistory.insert(0, record);
    if (askHistory.length > 8) askHistory = askHistory.sublist(0, 8);
    notifyListeners();
    await _persist(
      'askHistory',
      jsonEncode([for (final r in askHistory) r.toMap()]),
    );
  }

  Future<void> clearAskHistory() async {
    askHistory = [];
    notifyListeners();
    await _persist('askHistory', '[]');
  }

  DateTime get today {
    final n = _clock();
    return DateTime(n.year, n.month, n.day);
  }

  bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<Entry> entriesForDay(DateTime d) =>
      entries.where((e) => sameDay(e.date, d)).toList();

  double totalForDay(DateTime d) =>
      entriesForDay(d).fold(0.0, (s, e) => s + e.amount);

  double totalForMonth(int year, int month) => entries
      .where((e) => e.date.year == year && e.date.month == month)
      .fold(0.0, (s, e) => s + e.amount);

  List<Entry> entriesForMonth(int year, int month) => entries
      .where((e) => e.date.year == year && e.date.month == month)
      .toList();

  int activeDaysInMonth(int year, int month) =>
      entriesForMonth(year, month).map((e) => e.date.day).toSet().length;

  double totalForYear(int year) => entries
      .where((e) => e.date.year == year)
      .fold(0.0, (s, e) => s + e.amount);

  // ---------- 搜索 ----------
  // 月份-日期的分隔符不含小数点：10.5 要按金额 10.50 搜，
  // 日期请写 10-5、10/5、10月5日。
  static final RegExp _monthDayRe = RegExp(r'^(\d{1,2})[-/月](\d{1,2})日?$');
  static final RegExp _yearMonthRe = RegExp(r'^(\d{4})[-/.年](\d{1,2})月?$');
  static final RegExp _numberRe = RegExp(r'^\d+(\.\d+)?$');

  /// 全角数字/小圆点转半角，中文输入法下 `１０．５` 也能按金额搜。
  static String _normalize(String t) {
    final sb = StringBuffer();
    for (final r in t.runes) {
      if (r >= 0xFF10 && r <= 0xFF19) {
        sb.writeCharCode(r - 0xFF10 + 0x30); // ０-９
      } else if (r == 0x3002 || r == 0xFF0E || r == 0xFF61) {
        sb.write('.'); // 。．｡
      } else {
        sb.writeCharCode(r);
      }
    }
    return sb.toString();
  }

  /// 把输入切成关键词：全角转半角、去首尾 ¥ / 元，按空格拆，全部小写。
  static List<String> parseTerms(String raw) => raw
      .trim()
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .map(
        (t) =>
            _normalize(t)
                .replaceFirst(RegExp(r'^[¥￥]'), '')
                .replaceFirst(RegExp(r'元$'), ''),
      )
      .where((t) => t.isNotEmpty)
      .toList();

  static bool isNameTerm(String t) =>
      t.isNotEmpty &&
      !_numberRe.hasMatch(t) &&
      !_monthDayRe.hasMatch(t) &&
      !_yearMonthRe.hasMatch(t);

  bool _matches(Entry e, String term) {
    var m = _monthDayRe.firstMatch(term);
    if (m != null) {
      return e.date.month == int.parse(m.group(1)!) &&
          e.date.day == int.parse(m.group(2)!);
    }
    m = _yearMonthRe.firstMatch(term);
    if (m != null) {
      return e.date.year == int.parse(m.group(1)!) &&
          e.date.month == int.parse(m.group(2)!);
    }
    if (_numberRe.hasMatch(term)) {
      final amt = e.amount.toStringAsFixed(2);
      final padded = double.parse(term).toStringAsFixed(2);
      if (amt == padded) return true;
      if (amt.startsWith('$term.')) return true;
      if (term.contains('.') && amt.startsWith(term)) return true;
      return e.name.toLowerCase().contains(term);
    }
    return e.name.toLowerCase().contains(term);
  }

  /// scope: all | month | year
  List<Entry> searchEntries(String rawQuery, {String scope = 'all'}) {
    final terms = parseTerms(rawQuery);
    final t = today;
    final result = entries.where((e) {
      if (scope == 'month' &&
          !(e.date.year == t.year && e.date.month == t.month)) {
        return false;
      }
      if (scope == 'year' && e.date.year != t.year) return false;
      for (final term in terms) {
        if (!_matches(e, term)) return false;
      }
      return true;
    }).toList();

    result.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      if (byDate != 0) return byDate;
      return (b.id ?? 0).compareTo(a.id ?? 0);
    });
    return result;
  }

  List<Entry> get todayEntries => entriesForDay(today);
  double get todayTotal => totalForDay(today);
  double get monthTotal => totalForMonth(today.year, today.month);
  double get remain => budget - monthTotal;

  int get daysInMonth => DateTime(today.year, today.month + 1, 0).day;
  int get daysLeft => daysInMonth - today.day + 1;
  double get daily => remain / daysLeft;
  double get todayLeft => daily - todayTotal;

  /// 日预算：月预算均摊到本月天数
  double get dayBudget => budget / daysInMonth;

  /// 本月日均消费 = 本月已花 ÷ 已过天数
  double get monthAvg => monthTotal / today.day;

  // 本周：从每月 1 号起每 7 天一段，月底不足 7 天也算一段
  int get weekBlockStart => ((today.day - 1) ~/ 7) * 7 + 1;
  int get weekBlockEnd {
    final end = weekBlockStart + 6;
    return end > daysInMonth ? daysInMonth : end;
  }

  int get weekDaysCount => weekBlockEnd - weekBlockStart + 1;
  int get weekElapsed => today.day - weekBlockStart + 1;
  int get weekDaysLeft => weekBlockEnd - today.day + 1;

  double get weekTotal => entries
      .where(
        (e) =>
            e.date.year == today.year &&
            e.date.month == today.month &&
            e.date.day >= weekBlockStart &&
            e.date.day <= weekBlockEnd,
      )
      .fold(0.0, (s, e) => s + e.amount);

  /// 本月某天之前（不含当天）已花
  double monthTotalBefore(int day) => entries
      .where(
        (e) =>
            e.date.year == today.year &&
            e.date.month == today.month &&
            e.date.day < day,
      )
      .fold(0.0, (s, e) => s + e.amount);

  /// 第 [day] 天当天的「本月每日可用」快照：
  /// (本月预算 - 当天之前已花) ÷ 从当天到月底的天数
  double dailyAt(int day) {
    final left = daysInMonth - day + 1;
    if (left <= 0) return 0;
    return (budget - monthTotalBefore(day)) / left;
  }

  /// 本周总预算：在周首日锁定 = 当天本月每日可用 × 本周天数。
  /// 周内超支或省钱只影响本周剩余，不再回头改前面几周的基准。
  double get weekBase => dailyAt(weekBlockStart) * weekDaysCount;

  /// 本周还可花 = 本周总预算 - 本周已花（超支为负）
  double get weekRemain => weekBase - weekTotal;

  /// 本周进度条的可用额度：周首日锁定的本周总预算
  double get weekAvailableBase => weekBase;

  double get weekDaily =>
      weekDaysLeft > 0 ? weekRemain / weekDaysLeft : weekRemain;
  double get weekAvg => weekTotal / weekElapsed;

  Future<void> addEntries(List<ParseItem> items) => addEntriesTo(today, items);

  Future<void> addEntriesTo(DateTime date, List<ParseItem> items) async {
    await addDrafts(
      items
          .where((i) => i.ok)
          .map(
            (i) => DraftEntry(
              name: i.name,
              amount: i.amount,
              date: date,
              source: 'manual',
            ),
          )
          .toList(),
    );
  }

  Future<List<Entry>> _saveEntries(List<Entry> items) async {
    final insert = _insert;
    if (insert == null) return DB.insertEntries(items);

    // 保留测试的单条替身；生产路径始终走上面的数据库事务。
    final saved = <Entry>[];
    for (final item in items) {
      saved.add(await insert(item));
    }
    return saved;
  }

  /// 按各自日期整批落库，支持一句话跨天；失败时内存也不留下部分记录。
  Future<List<Entry>> addDrafts(List<DraftEntry> drafts) async {
    final added = await _saveEntries([
      for (final d in drafts)
        Entry(name: d.name, amount: d.amount, date: d.date, source: d.source),
    ]);
    entries.addAll(added);
    if (added.isNotEmpty) notifyListeners();
    return added;
  }

  /// 撤销刚记上的一批（只传 id，界面已经知道是哪些）。
  Future<void> deleteEntries(Iterable<int> ids) async {
    final wanted = ids.toSet();
    final remove = _delete;
    if (remove == null) {
      await DB.deleteEntries(wanted);
    } else {
      // 测试替身逐条执行；真实数据库走事务，并在全部成功后才改内存。
      for (final id in wanted) {
        await remove(id);
      }
    }
    entries.removeWhere((e) => wanted.contains(e.id));
    if (wanted.isNotEmpty) notifyListeners();
  }

  /// 合并导入：同名、同金额、同日期、同来源视为重复，跳过。
  Future<({int added, int skipped})> mergeEntries(List<Entry> incoming) async {
    String keyOf(Entry e) =>
        '${Entry.dateKey(e.date)}|${e.name}|'
        '${e.amount.toStringAsFixed(2)}|${e.source}';

    final seen = entries.map(keyOf).toSet();
    final unique = <Entry>[];
    var skipped = 0;
    for (final e in incoming) {
      if (!seen.add(keyOf(e))) {
        skipped++;
      } else {
        unique.add(e);
      }
    }
    final added = await _saveEntries(unique);
    entries.addAll(added);
    if (added.isNotEmpty) notifyListeners();
    return (added: added.length, skipped: skipped);
  }

  /// 覆盖导入：清空现有记录后整批写入；给了预算就一起更新。
  Future<void> replaceEntries(List<Entry> incoming, {double? budget}) async {
    final normalizedBudget = budget == null ? null : normalizeAmount(budget);
    if (budget != null && normalizedBudget == null) {
      throw ArgumentError.value(budget, 'budget', '金额必须有限且在允许范围内');
    }
    final replace = _replace ?? DB.replaceAll;
    entries = await replace(incoming);
    if (normalizedBudget != null) {
      this.budget = normalizedBudget;
      await _persist('budget', normalizedBudget.toString());
    }
    notifyListeners();
  }

  Future<void> deleteEntry(int id) async {
    await (_delete ?? DB.deleteEntry)(id);
    entries.removeWhere((e) => e.id == id);
    notifyListeners();
  }

  Future<void> _persist(String key, String value) async {
    await (_save ?? DB.saveSetting)(key, value);
  }

  Future<void> setBudget(double v) async {
    final normalized = normalizeAmount(v);
    if (normalized == null) {
      throw ArgumentError.value(v, 'value', '金额必须有限且在允许范围内');
    }
    await _persist('budget', normalized.toString());
    budget = normalized;
    notifyListeners();
  }

  Future<void> setThemeMode(String v) async {
    themeMode = v;
    await _persist('themeMode', v);
    notifyListeners();
  }

  Future<void> setDayNight(int dayHour, int nightHour) async {
    dayStartHour = dayHour;
    nightStartHour = nightHour;
    await _persist('dayStartHour', dayHour.toString());
    await _persist('nightStartHour', nightHour.toString());
    notifyListeners();
  }

  Future<void> setFontScale(double v) async {
    fontScale = v;
    await _persist('fontScale', v.toString());
    notifyListeners();
  }

  Future<void> setAiEnabled(bool v) async {
    aiEnabled = v;
    await _persist('aiEnabled', v ? '1' : '0');
    notifyListeners();
  }

  Future<void> setAiConfig({
    String? provider,
    String? baseUrl,
    String? model,
  }) async {
    if (provider != null) {
      aiProvider = provider;
      await _persist('aiProvider', provider);
    }
    if (baseUrl != null) {
      aiBaseUrl = baseUrl.trim();
      await _persist('aiBaseUrl', aiBaseUrl);
    }
    if (model != null) {
      aiModel = model.trim();
      await _persist('aiModel', aiModel);
    }
    notifyListeners();
  }
}
