import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';
import 'package:pocket_book/pages/today_page.dart';
import 'package:pocket_book/theme.dart';

void main() {
  WidgetController.hitTestWarningShouldBeFatal = true;

  testWidgets('观察条只露一条并常驻，没有展开或关闭入口', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppState(clock: () => DateTime(2026, 12, 4, 9));
    app.budget = 300;
    app.entries = [
      Entry(id: 1, name: '火锅', amount: 100, date: DateTime(2026, 12, 4)),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppColors.light),
        home: TodayPage(app: app),
      ),
    );
    await tester.pump();

    final banner = find.byKey(const ValueKey('insight-banner'));
    expect(banner, findsOneWidget);
    expect(find.textContaining('本周已超支'), findsOneWidget);
    expect(find.text('今日超支'), findsOneWidget);

    expect(find.byKey(const ValueKey('insight-dismiss')), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsNothing);

    await tester.ensureVisible(banner);
    await tester.pump();
    await tester.tap(
      find.descendant(of: banner, matching: find.byType(Text)).first,
    );
    // 常驻呼吸动画不会停，不能用 pumpAndSettle。
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('本月观察'), findsNothing);
    expect(banner, findsOneWidget);
  });

  testWidgets('没有记录时提示先记几笔，而不是编平稳', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppState(clock: () => DateTime(2026, 12, 4, 9));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppColors.light),
        home: TodayPage(app: app),
      ),
    );
    await tester.pump();

    final banner = find.byKey(const ValueKey('insight-banner'));
    expect(banner, findsOneWidget);
    expect(find.text('记几笔后开始观察'), findsOneWidget);
    expect(find.textContaining('本地计算 · 不联网'), findsOneWidget);
    expect(find.byKey(const ValueKey('insight-dismiss')), findsNothing);

    await tester.ensureVisible(banner);
    await tester.pump();
    await tester.tap(
      find.descendant(of: banner, matching: find.byType(Text)).first,
    );
    // 常驻呼吸动画不会停，不能用 pumpAndSettle。
    await tester.pump(const Duration(milliseconds: 500));
    expect(banner, findsOneWidget);
    expect(find.text('本月观察'), findsNothing);
  });

  testWidgets('有足够记录且没有警报时显示本月开销平稳', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppState(clock: () => DateTime(2026, 12, 4, 9));
    app.budget = 3000;
    app.entries = [
      Entry(id: 1, name: '早餐', amount: 10, date: DateTime(2026, 12, 1)),
      Entry(id: 2, name: '午餐', amount: 10, date: DateTime(2026, 12, 2)),
      Entry(id: 3, name: '晚餐', amount: 10, date: DateTime(2026, 12, 3)),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppColors.light),
        home: TodayPage(app: app),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('insight-banner')), findsOneWidget);
    expect(find.text('本月开销平稳'), findsOneWidget);
    expect(find.textContaining('暂无需要提醒的变化'), findsOneWidget);
  });
}
