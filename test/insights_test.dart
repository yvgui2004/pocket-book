import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/insights.dart';
import 'package:pocket_book/models.dart';

void main() {
  AppState stateAt(
    DateTime now, {
    double budget = 1200,
    List<Entry> entries = const [],
  }) {
    final app = AppState(clock: () => now);
    app.budget = budget;
    app.entries = entries;
    return app;
  }

  Entry e(int id, double amount, DateTime date) =>
      Entry(id: id, name: 'x$id', amount: amount, date: date);

  List<String> ids(AppState app) =>
      buildInsights(app).map((i) => i.id).toList();

  test('账本为空时不出观察', () {
    expect(buildInsights(stateAt(DateTime(2026, 12, 4))), isEmpty);
  });

  test('本周已超支：算日均要少花多少', () {
    final app = stateAt(
      DateTime(2026, 12, 4),
      budget: 300,
      entries: [e(1, 100, DateTime(2026, 12, 4))],
    );
    final list = buildInsights(app);
    expect(list, hasLength(1));
    final ins = list.single;
    expect(ins.id, 'week_over');
    expect(ins.level, InsightLevel.warn);
    expect(ins.kind, InsightKind.week);
    expect(ins.title, '本周已超支 ¥32.3');
    expect(ins.detail, '剩下 4 天，每天要少花 ¥8.1');
  });

  test('月底预测：累计满 5 天才预测', () {
    final early = stateAt(
      DateTime(2026, 12, 4),
      entries: [e(1, 1000, DateTime(2026, 12, 4))],
    );
    expect(ids(early), isNot(contains('forecast_over')));
    expect(ids(early), isNot(contains('forecast_under')));

    final app = stateAt(
      DateTime(2026, 12, 10),
      entries: [e(1, 600, DateTime(2026, 12, 2))],
    );
    final ins = buildInsights(app).single;
    expect(ins.id, 'forecast_over');
    expect(ins.title, '按当前速度，月底约花 ¥1860');
    expect(ins.detail, contains('超出预算 ¥660'));
  });

  test('本周和上一个等长窗口比，只报明显多花', () {
    final app = stateAt(
      DateTime(2026, 12, 10),
      budget: 5000,
      entries: [
        e(1, 50, DateTime(2026, 12, 6)), // 上周同期窗口 12/5-12/7
        e(2, 200, DateTime(2026, 12, 9)), // 本周 12/8-12/14
      ],
    );
    final up = buildInsights(app).firstWhere((i) => i.id == 'week_up');
    expect(up.title, '本周比上周同期多花 ¥150');
    expect(up.detail, '上周同期 ¥50，本周 ¥200');
  });

  test('上一个窗口不跨进本周', () {
    final app = stateAt(
      DateTime(2026, 12, 10),
      budget: 5000,
      entries: [
        e(1, 300, DateTime(2026, 12, 4)), // 在 12/5-12/7 之外
        e(2, 300, DateTime(2026, 12, 8)),
      ],
    );
    expect(ids(app), isNot(contains('week_up')));
  });

  test('本周额度偏紧：本周每日可用明显低于月均', () {
    final app = stateAt(
      DateTime(2026, 12, 10),
      budget: 800,
      entries: [e(1, 200, DateTime(2026, 12, 9))],
    );
    final tight = buildInsights(app).firstWhere((i) => i.id == 'week_tight');
    expect(tight.title, '本周额度偏紧');
    expect(tight.detail, contains('低于月均'));
  });

  test('省着花时给正向反馈', () {
    final app = stateAt(
      DateTime(2026, 12, 20),
      budget: 2000,
      entries: [e(1, 600, DateTime(2026, 12, 2))],
    );
    final good = buildInsights(app).firstWhere((i) => i.id == 'forecast_under');
    expect(good.level, InsightLevel.info);
    expect(good.title, contains('月底能剩'));
  });

  test('今天超出每日可用时提示', () {
    final app = stateAt(
      DateTime(2026, 12, 4),
      budget: 1200,
      entries: [e(1, 60, DateTime(2026, 12, 4))],
    );
    final ins = buildInsights(app).firstWhere((i) => i.id == 'today_over');
    expect(ins.level, InsightLevel.info);
    expect(ins.title, '今天已超出可用 ¥19.3');
    expect(ins.detail, '今天花了 ¥60，每天可用 ¥40.7');
  });

  test('本周已超支时不再重复提示今天超支', () {
    final app = stateAt(
      DateTime(2026, 12, 4),
      budget: 300,
      entries: [e(1, 100, DateTime(2026, 12, 4))],
    );
    expect(ids(app), isNot(contains('today_over')));
  });

  test('某样东西比上月同期明显多花', () {
    final app = stateAt(
      DateTime(2026, 12, 10),
      budget: 5000,
      entries: [
        Entry(id: 1, name: '火锅', amount: 100, date: DateTime(2026, 11, 5)),
        Entry(id: 2, name: '火锅', amount: 250, date: DateTime(2026, 12, 5)),
      ],
    );
    final ins = buildInsights(app).firstWhere((i) => i.id == 'name_up');
    expect(ins.kind, InsightKind.name);
    expect(ins.title, '「火锅」本月比上月同期多 ¥150');
    expect(ins.detail, '本月 ¥250，上月同期 ¥100');
  });

  test('小幅增加不报，跨年也能比', () {
    final small = stateAt(
      DateTime(2026, 12, 10),
      budget: 5000,
      entries: [
        Entry(id: 1, name: '火锅', amount: 100, date: DateTime(2026, 11, 5)),
        Entry(id: 2, name: '火锅', amount: 140, date: DateTime(2026, 12, 5)),
      ],
    );
    expect(ids(small), isNot(contains('name_up')));

    final crossYear = stateAt(
      DateTime(2027, 1, 10),
      budget: 5000,
      entries: [
        Entry(id: 1, name: '火锅', amount: 100, date: DateTime(2026, 12, 5)),
        Entry(id: 2, name: '火锅', amount: 250, date: DateTime(2027, 1, 5)),
      ],
    );
    expect(ids(crossYear), contains('name_up'));
  });

  test('观察条只在本次运行内关闭，重新打开恢复', () {
    final now = DateTime(2026, 12, 4, 9);
    final app = AppState(clock: () => now);
    expect(app.insightsDismissed, isFalse);

    app.dismissInsights();
    expect(app.insightsDismissed, isTrue);

    // 模拟重新打开 App：新实例不继承关闭状态。
    final reopened = AppState(clock: () => now);
    expect(reopened.insightsDismissed, isFalse);
  });
}
