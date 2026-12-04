import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/widgets/animated_ledger.dart';

Widget host(Widget child, {bool disableAnimations = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: Scaffold(body: Center(child: child)),
  ),
);

Widget number(double value) => AnimatedLedgerValue<double>(
  value: value,
  lerp: (a, b, t) => a + (b - a) * t,
  builder: (context, v) => Text(v.toStringAsFixed(2)),
);

double readNumber(WidgetTester tester) =>
    double.parse(tester.widget<Text>(find.byType(Text)).data!);

void main() {
  test('补间端点精确、百分比为空时直接取新值', () {
    const a = HeroLedgerValues(
      todayLeft: 10,
      todayTotal: 5,
      allowance: 15,
      usedPct: 33.333,
    );
    const b = HeroLedgerValues(
      todayLeft: -4,
      todayTotal: 19,
      allowance: 15,
      usedPct: null,
    );

    final start = HeroLedgerValues.lerp(a, b, 0);
    expect(start, a);
    final end = HeroLedgerValues.lerp(a, b, 1);
    expect(end, b);

    final mid = HeroLedgerValues.lerp(a, b, 0.5);
    expect(mid.todayLeft, closeTo(3, 1e-9));
    expect(mid.todayTotal, closeTo(12, 1e-9));
    expect(mid.usedPct, isNull);
  });

  test('预算补间的进度始终落在 0 到 1', () {
    const a = BudgetLedgerValues(
      remain: 80,
      spent: 20,
      pct: 0.2,
      daily: 8,
      avg: 4,
    );
    const b = BudgetLedgerValues(
      remain: -20,
      spent: 120,
      pct: 1,
      daily: -2,
      avg: 24,
    );
    for (var i = 0; i <= 10; i++) {
      final v = BudgetLedgerValues.lerp(a, b, i / 10);
      expect(v.pct, inInclusiveRange(0, 1));
    }
    expect(BudgetLedgerValues.lerp(a, b, 1), b);
  });

  testWidgets('首帧直接显示目标值，不播动画', (tester) async {
    await tester.pumpWidget(host(number(10)));
    await tester.pump();
    expect(find.text('10.00'), findsOneWidget);
  });

  testWidgets('数值从当前值补齐到新值，960ms 落定', (tester) async {
    late StateSetter setHost;
    var target = 10.0;
    await tester.pumpWidget(
      host(
        StatefulBuilder(
          builder: (context, setState) {
            setHost = setState;
            return number(target);
          },
        ),
      ),
    );
    expect(find.text('10.00'), findsOneWidget);

    setHost(() => target = 20);
    await tester.pump();
    expect(find.text('10.00'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 480));
    expect(readNumber(tester), closeTo(18.75, 0.001));

    await tester.pump(const Duration(milliseconds: 480));
    expect(find.text('20.00'), findsOneWidget);
  });

  testWidgets('动画中途改目标，从当前显示值接着走', (tester) async {
    late StateSetter setHost;
    var target = 10.0;
    await tester.pumpWidget(
      host(
        StatefulBuilder(
          builder: (context, setState) {
            setHost = setState;
            return number(target);
          },
        ),
      ),
    );

    setHost(() => target = 20);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 480));
    expect(readNumber(tester), closeTo(18.75, 0.001));

    setHost(() => target = 0);
    await tester.pump();
    expect(readNumber(tester), closeTo(18.75, 0.001));

    await tester.pump(const Duration(milliseconds: 480));
    expect(readNumber(tester), closeTo(2.34, 0.001));

    await tester.pump(const Duration(milliseconds: 480));
    expect(find.text('0.00'), findsOneWidget);
  });

  testWidgets('系统关闭动画时直接跳到终值', (tester) async {
    late StateSetter setHost;
    var target = 10.0;
    await tester.pumpWidget(
      host(
        StatefulBuilder(
          builder: (context, setState) {
            setHost = setState;
            return number(target);
          },
        ),
        disableAnimations: true,
      ),
    );
    expect(find.text('10.00'), findsOneWidget);

    setHost(() => target = 20);
    await tester.pump();
    expect(find.text('20.00'), findsOneWidget);
  });
}
