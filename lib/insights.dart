import 'app_state.dart';
import 'models.dart';

enum InsightLevel { info, warn }

enum InsightKind { week, forecast, weekOverWeek, today, name }

class Insight {
  final String id;
  final InsightKind kind;
  final InsightLevel level;
  final String title;
  final String detail;

  const Insight({
    required this.id,
    required this.kind,
    required this.level,
    required this.title,
    required this.detail,
  });
}

/// 纯本地观察：本周超支、月底预测、本周与上一个等长窗口的对比。
/// 只在有明确结论时返回；没有就空着，不凑数、不制造焦虑。
List<Insight> buildInsights(AppState app) {
  final today = app.today;
  final out = <Insight>[];

  // 1. 本周已经超支 —— 最即时，排最前。
  if (app.weekElapsed >= 2 && app.weekRemain < -1 && app.weekDaysLeft > 0) {
    final cut = -app.weekRemain / app.weekDaysLeft;
    out.add(
      Insight(
        id: 'week_over',
        kind: InsightKind.week,
        level: InsightLevel.warn,
        title: '本周已超支 ${_money(-app.weekRemain)}',
        detail: '剩下 ${app.weekDaysLeft} 天，每天要少花 ${_money(cut)}',
      ),
    );
  }

  // 2. 今天已经超出每日可用 —— 本周没超时才提示，避免两条坏消息一起上。
  final todayOver = app.todayTotal - app.daily;
  if (app.weekRemain >= -1 &&
      app.daily > 0 &&
      app.todayTotal > 0 &&
      todayOver >= 10) {
    out.add(
      Insight(
        id: 'today_over',
        kind: InsightKind.today,
        level: InsightLevel.info,
        title: '今天已超出可用 ${_money(todayOver)}',
        detail: '今天花了 ${_money(app.todayTotal)}，每天可用 ${_money(app.daily)}',
      ),
    );
  }

  // 3. 月底预测：至少积累 5 天再预测，避免月初一两笔大额吓人。
  final elapsed = today.day;
  double? forecast;
  if (elapsed >= 5 && app.monthTotal > 0) {
    forecast = app.monthTotal / elapsed * app.daysInMonth;
    final over = forecast - app.budget;
    if (forecast > app.budget * 1.02 && over >= 10) {
      out.add(
        Insight(
          id: 'forecast_over',
          kind: InsightKind.forecast,
          level: InsightLevel.warn,
          title: '按当前速度，月底约花 ${_money(forecast)}',
          detail: app.remain >= 0
              ? '超出预算 ${_money(over)}，剩下 ${app.daysLeft} 天每天可用 ${_money(app.daily)}'
              : '已经超出预算 ${_money(-app.remain)}，剩下 ${app.daysLeft} 天',
        ),
      );
    }
  }

  // 3. 和上一个等长窗口比：只报「明显多花」，少花不打扰。
  final prev = _previousWindow(app, today);
  if (app.weekElapsed >= 3) {
    final prevSpent = _sumRange(app.entries, prev.start, prev.end);
    final delta = app.weekTotal - prevSpent;
    final threshold = prevSpent * 0.2 > 20 ? prevSpent * 0.2 : 20.0;
    if (prevSpent > 0 && delta >= threshold) {
      out.add(
        Insight(
          id: 'week_up',
          kind: InsightKind.weekOverWeek,
          level: InsightLevel.info,
          title: '本周比上周同期多花 ${_money(delta)}',
          detail: '上周同期 ${_money(prevSpent)}，本周 ${_money(app.weekTotal)}',
        ),
      );
    }
  }

  // 4. 某一样东西本月比上月同期明显多花。
  final nameUp = _biggestNameIncrease(app, today);
  if (nameUp != null) {
    out.add(
      Insight(
        id: 'name_up',
        kind: InsightKind.name,
        level: InsightLevel.info,
        title: '「${nameUp.name}」本月比上月同期多 ${_money(nameUp.delta)}',
        detail: '本月 ${_money(nameUp.current)}，上月同期 ${_money(nameUp.previous)}',
      ),
    );
  }

  // 5. 本周额度比月均紧，但还没超。
  if (app.weekElapsed >= 3 &&
      app.weekRemain >= -1 &&
      app.weekDaysLeft > 0 &&
      app.weekDaily > 0 &&
      app.weekDaily < app.daily * 0.8 &&
      app.daily - app.weekDaily >= 5) {
    out.add(
      Insight(
        id: 'week_tight',
        kind: InsightKind.week,
        level: InsightLevel.info,
        title: '本周额度偏紧',
        detail: '每天可用 ${_money(app.weekDaily)}，低于月均 ${_money(app.daily)}',
      ),
    );
  }

  // 6. 正向反馈放最后，有坏消息时不抢镜。
  if (forecast != null &&
      elapsed >= 10 &&
      forecast <= app.budget * 0.85 &&
      app.budget - forecast >= 20) {
    out.add(
      Insight(
        id: 'forecast_under',
        kind: InsightKind.forecast,
        level: InsightLevel.info,
        title: '按当前速度，月底能剩 ${_money(app.budget - forecast)}',
        detail: '剩下 ${app.daysLeft} 天每天可用 ${_money(app.daily)}',
      ),
    );
  }

  return out;
}

({double delta, String name, double current, double previous})?
_biggestNameIncrease(AppState app, DateTime today) {
  if (today.day < 3) return null;
  final lastMonthLength = DateTime(today.year, today.month, 0).day;
  final cutoff = today.day < lastMonthLength ? today.day : lastMonthLength;

  final current = <String, double>{};
  final previous = <String, double>{};
  for (final e in app.entries) {
    final name = e.name.trim();
    if (name.isEmpty) continue;
    if (e.date.year == today.year &&
        e.date.month == today.month &&
        e.date.day <= today.day) {
      current[name] = (current[name] ?? 0) + e.amount;
    } else if (e.date.year == today.year &&
        e.date.month == today.month - 1 &&
        e.date.day <= cutoff) {
      previous[name] = (previous[name] ?? 0) + e.amount;
    } else if (today.month == 1 &&
        e.date.year == today.year - 1 &&
        e.date.month == 12 &&
        e.date.day <= cutoff) {
      previous[name] = (previous[name] ?? 0) + e.amount;
    }
  }

  ({double delta, String name, double current, double previous})? best;
  for (final entry in previous.entries) {
    final prev = entry.value;
    if (prev < 10) continue;
    final cur = current[entry.key] ?? 0;
    final delta = cur - prev;
    final threshold = prev * 0.5 > 30 ? prev * 0.5 : 30.0;
    if (cur < 50 || delta < threshold) continue;
    if (best == null || delta > best.delta) {
      best = (delta: delta, name: entry.key, current: cur, previous: prev);
    }
  }
  return best;
}

/// 本周开始前的 [AppState.weekElapsed] 天，作为「上周同期」窗口。
/// 不按周段对齐，避免上个月最后一段只有 1-3 天时没法比较。
({DateTime start, DateTime end}) _previousWindow(AppState app, DateTime today) {
  final currentStart = DateTime(today.year, today.month, app.weekBlockStart);
  final prevEnd = currentStart.subtract(const Duration(days: 1));
  final prevStart = prevEnd.subtract(Duration(days: app.weekElapsed - 1));
  return (start: prevStart, end: prevEnd);
}

double _sumRange(List<Entry> entries, DateTime start, DateTime end) {
  var sum = 0.0;
  for (final e in entries) {
    final d = DateTime(e.date.year, e.date.month, e.date.day);
    if (!d.isBefore(start) && !d.isAfter(end)) sum += e.amount;
  }
  return sum;
}

/// 观察条上金额只保留必要精度：100 以上取整，以下留一位小数（.0 省略）。
String _money(double v) {
  final sign = v < 0 ? '-' : '';
  final a = v.abs();
  var n = a >= 100 ? a.round().toString() : a.toStringAsFixed(1);
  if (n.endsWith('.0')) n = n.substring(0, n.length - 2);
  return '$sign¥$n';
}
