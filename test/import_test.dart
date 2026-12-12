import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/import.dart';
import 'package:pocket_book/models.dart';
import 'package:pocket_book/pages/settings_page.dart';
import 'package:pocket_book/theme.dart';

var _nextId = 100;

AppState testApp() {
  final app = AppState(
    clock: () => DateTime(2026, 12, 4, 12),
    insert: (e) async => Entry(
      id: ++_nextId,
      name: e.name,
      amount: e.amount,
      date: e.date,
      source: e.source,
    ),
    replace: (items) async => [
      for (final e in items)
        Entry(
          id: ++_nextId,
          name: e.name,
          amount: e.amount,
          date: e.date,
          source: e.source,
        ),
    ],
    saveSetting: (_, _) async {},
  );
  app.budget = 1200;
  app.entries = [
    Entry(id: 1, name: '食堂', amount: 300, date: DateTime(2026, 12, 1)),
    Entry(id: 2, name: '奶茶', amount: 20, date: DateTime(2026, 12, 3)),
  ];
  return app;
}

Widget host(Widget page) =>
    MaterialApp(theme: buildAppTheme(AppColors.light), home: page);

Future<void> pumpSettings(
  WidgetTester tester,
  AppState app,
  Future<ImportedLedger?> Function() pick,
) async {
  tester.view.physicalSize = const Size(400, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(host(SettingsPage(app: app, importLedger: pick)));
  await tester.pump();
}

void main() {
  testWidgets('合并导入跳过重复记录', (tester) async {
    final app = testApp();
    final imported = ImportedLedger([
      Entry(id: 9, name: '奶茶', amount: 20, date: DateTime(2026, 12, 3)),
      Entry(
        id: 10,
        name: '地铁',
        amount: 4,
        date: DateTime(2026, 12, 4),
        source: 'ai',
      ),
    ]);
    await pumpSettings(tester, app, () async => imported);

    await tester.tap(find.text('导入账本'));
    await tester.pumpAndSettle();

    expect(find.text('导入 2 笔'), findsOneWidget);
    await tester.tap(find.text('合并'));
    await tester.pumpAndSettle();

    expect(app.entries, hasLength(3));
    expect(app.entries.last.name, '地铁');
    expect(app.entries.last.source, 'ai');
    expect(find.text('已合并 1 笔，跳过 1 笔重复'), findsOneWidget);
  });

  testWidgets('覆盖导入替换全部记录和预算', (tester) async {
    final app = testApp();
    final imported = ImportedLedger([
      Entry(id: 1, name: '超市', amount: 88, date: DateTime(2026, 11, 20)),
      Entry(id: 2, name: '打车', amount: 50, date: DateTime(2026, 11, 30)),
    ], budget: 900);
    await pumpSettings(tester, app, () async => imported);

    await tester.tap(find.text('导入账本'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('覆盖'));
    await tester.pumpAndSettle();

    expect(app.entries, hasLength(2));
    expect(app.entries.first.name, '超市');
    expect(app.budget, 900);
    expect(find.text('已导入 2 笔，原记录已清空'), findsOneWidget);
  });

  testWidgets('取消选择文件不导入', (tester) async {
    final app = testApp();
    await pumpSettings(tester, app, () async => null);

    await tester.tap(find.text('导入账本'));
    await tester.pumpAndSettle();

    expect(app.entries, hasLength(2));
    expect(find.text('已取消导入'), findsOneWidget);
  });

  testWidgets('快照解析失败时不弹覆盖、现有账目和预算原样保留', (tester) async {
    final app = testApp();
    await pumpSettings(
      tester,
      app,
      () async => throw const FormatException('账本里有 1 条无效记录，未导入任何数据'),
    );

    await tester.tap(find.text('导入账本'));
    await tester.pumpAndSettle();

    expect(find.textContaining('账本里有 1 条无效记录'), findsOneWidget);
    expect(find.textContaining('覆盖：清空现有'), findsNothing);
    expect(app.entries, hasLength(2));
    expect(app.budget, 1200);
  });
}
