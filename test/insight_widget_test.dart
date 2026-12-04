import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';
import 'package:pocket_book/pages/today_page.dart';
import 'package:pocket_book/theme.dart';

void main() {
  testWidgets('观察条只露一条，点开看全部，关闭后重启恢复', (tester) async {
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

    expect(find.byKey(const ValueKey('insight-banner')), findsOneWidget);
    expect(find.textContaining('本周已超支'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('insight-banner')));
    await tester.pumpAndSettle();
    expect(find.text('本月观察'), findsOneWidget);
    expect(find.textContaining('只根据账本里的记录估算'), findsOneWidget);

    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.text('本月观察'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('insight-dismiss')));
    await tester.pump();
    expect(find.byKey(const ValueKey('insight-banner')), findsNothing);

    // 重新打开 App（新的 AppState）后恢复显示。
    final reopened = AppState(clock: () => DateTime(2026, 12, 4, 9));
    reopened.budget = 300;
    reopened.entries = [
      Entry(id: 1, name: '火锅', amount: 100, date: DateTime(2026, 12, 4)),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppColors.light),
        home: TodayPage(app: reopened),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('insight-banner')), findsOneWidget);
  });

  testWidgets('没有可说的就不占位置', (tester) async {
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

    expect(find.byKey(const ValueKey('insight-banner')), findsNothing);
  });
}
