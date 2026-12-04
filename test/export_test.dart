import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/export.dart';
import 'package:pocket_book/pages/settings_page.dart';
import 'package:pocket_book/theme.dart';

void main() {
  testWidgets('设置页导出账本给出结果提示', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppState(clock: () => DateTime(2026, 12, 4, 12));
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppColors.light),
        home: SettingsPage(
          app: app,
          exportLedger: () async {
            calls++;
            return ExportStatus.saved;
          },
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('导出账本'));
    await tester.pumpAndSettle();

    expect(calls, 1);
    expect(find.text('已导出，桌面 MCP 可以读这个文件'), findsOneWidget);
  });

  testWidgets('取消导出不报错', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppState(clock: () => DateTime(2026, 12, 4, 12));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppColors.light),
        home: SettingsPage(
          app: app,
          exportLedger: () async => ExportStatus.cancelled,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('导出账本'));
    await tester.pumpAndSettle();

    expect(find.text('已取消导出'), findsOneWidget);
  });
}
