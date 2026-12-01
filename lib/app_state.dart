import 'package:flutter/foundation.dart';

import 'db.dart';
import 'models.dart';

class AppState extends ChangeNotifier {
  final DateTime Function() _clock;

  /// [clock] 仅用于测试固定「今天」，正常运行时取系统时间。
  AppState({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  List<Entry> entries = [];
  double budget = 1200;
  String themeMode = 'auto'; // auto | system | light | dark
  int dayStartHour = 7;
  int nightStartHour = 19;
  double fontScale = 1.0;
  bool loaded = false;

  Future<void> load() async {
    entries = await DB.loadEntries();
    final s = await DB.loadSettings();
    budget = double.tryParse(s['budget'] ?? '') ?? 1200;
    themeMode = s['themeMode'] ?? 'auto';
    dayStartHour = int.tryParse(s['dayStartHour'] ?? '') ?? 7;
    nightStartHour = int.tryParse(s['nightStartHour'] ?? '') ?? 19;
    fontScale = double.tryParse(s['fontScale'] ?? '') ?? 1.0;
    loaded = true;
    notifyListeners();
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
      .map((t) => _normalize(t)
          .replaceFirst(RegExp(r'^[¥￥]'), '')
          .replaceFirst(RegExp(r'元$'), ''))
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
      if (scope == 'month' && !(e.date.year == t.year && e.date.month == t.month)) {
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
      .where((e) =>
          e.date.year == today.year &&
          e.date.month == today.month &&
          e.date.day >= weekBlockStart &&
          e.date.day <= weekBlockEnd)
      .fold(0.0, (s, e) => s + e.amount);

  /// 本月某天之前（不含当天）已花
  double monthTotalBefore(int day) => entries
      .where((e) =>
          e.date.year == today.year &&
          e.date.month == today.month &&
          e.date.day < day)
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

  double get weekDaily => weekDaysLeft > 0 ? weekRemain / weekDaysLeft : weekRemain;
  double get weekAvg => weekTotal / weekElapsed;

  Future<void> addEntries(List<ParseItem> items) => addEntriesTo(today, items);

  Future<void> addEntriesTo(DateTime date, List<ParseItem> items) async {
    for (final it in items.where((i) => i.ok)) {
      final e = await DB.insertEntry(
        Entry(name: it.name, amount: it.amount, date: date),
      );
      entries.add(e);
    }
    notifyListeners();
  }

  Future<void> deleteEntry(int id) async {
    entries.removeWhere((e) => e.id == id);
    notifyListeners();
    await DB.deleteEntry(id);
  }

  Future<void> setBudget(double v) async {
    budget = v;
    await DB.saveSetting('budget', v.toString());
    notifyListeners();
  }

  Future<void> setThemeMode(String v) async {
    themeMode = v;
    await DB.saveSetting('themeMode', v);
    notifyListeners();
  }

  Future<void> setDayNight(int dayHour, int nightHour) async {
    dayStartHour = dayHour;
    nightStartHour = nightHour;
    await DB.saveSetting('dayStartHour', dayHour.toString());
    await DB.saveSetting('nightStartHour', nightHour.toString());
    notifyListeners();
  }

  Future<void> setFontScale(double v) async {
    fontScale = v;
    await DB.saveSetting('fontScale', v.toString());
    notifyListeners();
  }
}