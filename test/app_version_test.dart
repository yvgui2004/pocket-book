import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/pages/settings_page.dart';
import 'package:pocket_book/theme.dart';

void main() {
  testWidgets('关于版本读取构建时的应用版本而不是硬编码', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const channel = MethodChannel('pocket_book/export');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getVersionName') {
        calls++;
        return '1.0.99';
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppColors.light),
        home: SettingsPage(app: AppState()),
      ),
    );
    await tester.pump();

    expect(calls, 1);
    expect(find.text('版本 1.0.99'), findsOneWidget);
    expect(find.text('版本 1.0.25'), findsNothing);
  });
}
