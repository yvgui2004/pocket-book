import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';
import 'package:pocket_book/pages/bills_page.dart';
import 'package:pocket_book/pages/search_page.dart';
import 'package:pocket_book/pages/settings_page.dart';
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

Widget host(Widget page, double scale) => MaterialApp(
  theme: buildAppTheme(AppColors.light),
  home: page,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
);

Future<void> pump(
  WidgetTester tester,
  Widget page,
  Size size, {
  double scale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(host(page, scale));
  await tester.pump();
}

void main() {
  const sizes = [
    Size(320, 640),
    Size(360, 720),
    Size(412, 915),
    Size(600, 900),
  ];

  for (final size in sizes) {
    for (final scale in [0.9, 1.0]) {
      testWidgets('今日页 $size ×$scale 不溢出', (tester) async {
        final app = demoState();
        app.fontScale = scale;
        await pump(tester, TodayPage(app: app), size, scale: scale);
        expect(tester.takeException(), isNull);
      });

      testWidgets('账单页 $size ×$scale 不溢出', (tester) async {
        final app = demoState();
        app.fontScale = scale;
        await pump(tester, BillsPage(app: app), size, scale: scale);
        expect(tester.takeException(), isNull);
      });

      testWidgets('账单年视图 $size ×$scale 不溢出', (tester) async {
        final app = demoState();
        app.fontScale = scale;
        await pump(tester, BillsPage(app: app), size, scale: scale);
        await tester.tap(find.text('年'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.textContaining('年度已花'), findsOneWidget);
      });

      testWidgets('搜索页 $size ×$scale 不溢出', (tester) async {
        final app = demoState();
        app.fontScale = scale;
        await pump(tester, SearchPage(app: app), size, scale: scale);
        await tester.enterText(find.byType(TextField), '食堂 300');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('食堂'), findsOneWidget);
      });

      testWidgets('设置页 $size ×$scale 不溢出', (tester) async {
        final app = demoState();
        app.fontScale = scale;
        await pump(tester, SettingsPage(app: app), size, scale: scale);
        expect(tester.takeException(), isNull);
        expect(find.text('1493442405@qq.com'), findsOneWidget);
      });
    }
  }

  // 系统字号放大后，今日页整页可滚，不能再出现 RenderFlex 溢出。
  for (final size in sizes) {
    for (final scale in [1.3, 1.6, 2.0]) {
      testWidgets('今日页大字 $size ×$scale 不溢出', (tester) async {
        final app = demoState();
        app.fontScale = scale;
        await pump(tester, TodayPage(app: app), size, scale: scale);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
