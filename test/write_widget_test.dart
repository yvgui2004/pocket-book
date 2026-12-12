import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';
import 'package:pocket_book/pages/bills_page.dart';
import 'package:pocket_book/pages/search_page.dart';
import 'package:pocket_book/theme.dart';

Widget host(Widget page) =>
    MaterialApp(theme: buildAppTheme(AppColors.light), home: page);

void main() {
  testWidgets('补记落库期间重复点击只提交一次', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final gate = Completer<Entry>();
    var calls = 0;
    final app = AppState(
      clock: () => DateTime(2026, 12, 12, 12),
      insert: (e) {
        calls++;
        return gate.future;
      },
    );
    await tester.pumpWidget(host(BillsPage(app: app)));
    await tester.tap(find.text('补记一笔'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '炒饭10');
    await tester.pump();

    await tester.tap(find.text('记上'));
    await tester.pump();
    await tester.tap(find.text('记上'));
    await tester.pump();

    expect(calls, 1);
    gate.complete(
      Entry(id: 1, name: '炒饭', amount: 10, date: DateTime(2026, 12, 12)),
    );
    await tester.pumpAndSettle();
    expect(app.entries, hasLength(1));
  });

  testWidgets('搜索页删除失败时保留条目且不提示成功', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final app = AppState(
      clock: () => DateTime(2026, 12, 12, 12),
      deleteEntry: (_) async => throw StateError('磁盘失败'),
    );
    app.entries = [
      Entry(id: 1, name: '奶茶', amount: 12, date: DateTime(2026, 12, 12)),
    ];
    await tester.pumpWidget(host(SearchPage(app: app)));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '奶茶');
    await tester.pump();

    final entryText = find.descendant(
      of: find.byType(Dismissible),
      matching: find.text('奶茶'),
    );
    await tester.drag(entryText, const Offset(-500, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(app.entries, hasLength(1));
    expect(entryText, findsOneWidget);
    expect(find.textContaining('已删除'), findsNothing);
    expect(find.textContaining('删除失败'), findsOneWidget);
  });
}
