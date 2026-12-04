import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';

void main() {
  AppState stateAt(
    DateTime now, {
    double budget = 1200,
    List<Entry> entries = const [],
  }) {
    final app = AppState(clock: () => now);
    app.budget = budget;
    app.entries = entries
        .map(
          (e) => Entry(id: e.id, name: e.name, amount: e.amount, date: e.date),
        )
        .toList();
    return app;
  }

  Entry e(int id, double amount, DateTime date) =>
      Entry(id: id, name: 'x$id', amount: amount, date: date);

  group('周边界：每月 1/8/15/22/29 起每 7 天一段', () {
    test('各天落在哪一段', () {
      expect(stateAt(DateTime(2026, 11, 1)).weekBlockStart, 1);
      expect(stateAt(DateTime(2026, 11, 7)).weekBlockStart, 1);
      expect(stateAt(DateTime(2026, 11, 8)).weekBlockStart, 8);
      expect(stateAt(DateTime(2026, 11, 22)).weekBlockStart, 22);
      expect(stateAt(DateTime(2026, 11, 29)).weekBlockStart, 29);
    });

    test('月底不足 7 天也算一段：11 月 29 日段只有 2 天', () {
      final app = stateAt(DateTime(2026, 11, 29, 12));
      expect(app.weekBlockEnd, 30);
      expect(app.weekDaysCount, 2);
      expect(app.weekDaysLeft, 2);
    });
  });

  group('周首日锁定：本月每日可用 = 本周每日可用', () {
    test('11/15 周首日，三项日均额度相同', () {
      final app = stateAt(
        DateTime(2026, 11, 15),
        entries: [
          e(1, 100, DateTime(2026, 11, 3)),
          e(2, 50, DateTime(2026, 11, 12)),
        ],
      );
      expect(app.weekBlockStart, 15);
      expect(app.remain, closeTo(1050, 1e-9));
      expect(app.daysLeft, 16);
      expect(app.daily, closeTo(65.625, 1e-9)); // 1050 / 16
      expect(app.weekBase, closeTo(459.375, 1e-9)); // 65.625 × 7
      expect(app.weekDaily, closeTo(65.625, 1e-9)); // 459.375 / 7
      expect(app.weekRemain, closeTo(app.weekBase, 1e-9));
    });

    test('本月每日可用与本周每日可用严格相等（周首日、未花钱）', () {
      expect(
        stateAt(DateTime(2026, 11, 1)).weekDaily,
        closeTo(stateAt(DateTime(2026, 11, 1)).daily, 1e-9),
      );
      for (final day in [8, 15, 22, 29]) {
        final app = stateAt(
          DateTime(2026, 11, day),
          entries: [
            e(1, 80, DateTime(2026, 11, 2)), // 周首日之前的支出
          ],
        );
        expect(
          app.weekDaily,
          closeTo(app.daily, 1e-9),
          reason: '11/$day 两天均额度应一致',
        );
      }
    });
  });

  group('周中超支：本周每日可用降得比本月每日可用更快', () {
    test('本周前两天超支 250，本周日均跌破本月日均', () {
      final app = stateAt(
        DateTime(2026, 11, 17),
        entries: [
          e(1, 100, DateTime(2026, 11, 15)),
          e(2, 150, DateTime(2026, 11, 16)),
        ],
      );
      expect(app.weekBlockStart, 15);
      expect(app.weekDaysLeft, 5); // 17..21
      expect(app.weekBase, closeTo(525, 1e-9)); // 1200/16 × 7
      expect(app.weekRemain, closeTo(275, 1e-9)); // 525 - 250
      expect(app.weekDaily, closeTo(55, 1e-9)); // 275 / 5
      expect(app.daily, closeTo(950 / 14, 1e-9)); // 本月没这么惨
      expect(app.weekDaily, lessThan(app.daily));
    });

    test('本周省钱，本周日均高于本月日均', () {
      final app = stateAt(
        DateTime(2026, 11, 17),
        entries: [e(1, 50, DateTime(2026, 11, 15))],
      );
      expect(app.weekRemain, closeTo(475, 1e-9)); // 525 - 50
      expect(app.weekDaily, closeTo(95, 1e-9)); // 475 / 5
      expect(app.weekDaily, greaterThan(app.daily));
    });

    test('周内花多少钱都不改本周总预算（基准只在周首日定一次）', () {
      final baseAtStart = stateAt(
        DateTime(2026, 11, 15),
        entries: [e(1, 100, DateTime(2026, 11, 12))],
      ).weekBase;
      final baseMidWeek = stateAt(
        DateTime(2026, 11, 18),
        entries: [
          e(1, 100, DateTime(2026, 11, 12)),
          e(2, 300, DateTime(2026, 11, 16)),
          e(3, 80, DateTime(2026, 11, 17)),
        ],
      ).weekBase;
      expect(baseMidWeek, closeTo(baseAtStart, 1e-9));
      expect(baseMidWeek, closeTo(481.25, 1e-9)); // 1100/16 × 7
    });
  });

  group('最后一段与超支', () {
    test('11/29 最后一段：预算直接按剩余天数摊', () {
      final app = stateAt(
        DateTime(2026, 11, 29),
        entries: [e(1, 12, DateTime(2026, 11, 29))],
      );
      expect(app.dailyAt(29), closeTo(600, 1e-9)); // 1200 / 2
      expect(app.weekBase, closeTo(1200, 1e-9)); // 600 × 2
      expect(app.weekRemain, closeTo(1188, 1e-9));
      expect(app.weekDaily, closeTo(594, 1e-9));
      expect(app.weekRemain, closeTo(app.remain, 1e-9));
    });

    test('本月已超支：本周可花为负，不再归零', () {
      final app = stateAt(
        DateTime(2026, 11, 17),
        budget: 1000,
        entries: [e(1, 1200, DateTime(2026, 11, 2))],
      );
      expect(app.dailyAt(15), closeTo(-12.5, 1e-9)); // (1000-1200)/16
      expect(app.weekBase, closeTo(-87.5, 1e-9));
      expect(app.weekRemain, lessThan(0));
      expect(app.weekDaily, lessThan(0));
    });

    test('前几天超支，后面几周基准随之变低', () {
      final noOverspend = stateAt(DateTime(2026, 11, 22));
      final overspent = stateAt(
        DateTime(2026, 11, 22),
        entries: [
          e(1, 400, DateTime(2026, 11, 10)), // 上一段花超
        ],
      );
      expect(overspent.weekBase, lessThan(noOverspend.weekBase));
      expect(overspent.weekDaily, closeTo(overspent.daily, 1e-9));
    });
  });
}
