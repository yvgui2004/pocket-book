import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';
import 'package:pocket_book/pages/today_page.dart';
import 'package:pocket_book/theme.dart';

AppState demoState() {
  final app = AppState();
  final t = app.today;
  app.entries = [
    Entry(name: '炒饭', amount: 10, date: t),
    Entry(name: '奶茶', amount: 5, date: t),
    Entry(name: '食堂', amount: 300, date: DateTime(t.year, t.month, 1)),
    Entry(name: '超市', amount: 88, date: DateTime(t.year, t.month, 3)),
  ];
  return app;
}

void main() {
  testWidgets('首页红线固定在页面左缘，不随列表滚动', (tester) async {
    tester.view.physicalSize = const Size(360, 560);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppColors.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: TodayPage(app: demoState()),
      ),
    );
    await tester.pump();

    final binding = find.byKey(const Key('today-binding'));
    expect(binding, findsOneWidget);
    // 线属于页面框架，不在滚动内容里。
    expect(
      find.ancestor(of: binding, matching: find.byType(SingleChildScrollView)),
      findsNothing,
    );

    final before = tester.getRect(binding);
    expect(before.top, 62); // 外层 4 + 顶栏 48 + 10

    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    final pixelsBefore = position.pixels;
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -160),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(position.pixels, greaterThan(pixelsBefore));

    // 列表滚了，红线原地不动。
    expect(tester.getRect(binding), before);
  });

  testWidgets('AI 入口入场与呼吸不抛异常', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppColors.light),
        home: TodayPage(app: demoState()),
      ),
    );
    // 覆盖整段入场（1.44s）和多个呼吸周期（3s）。
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
  });
}
