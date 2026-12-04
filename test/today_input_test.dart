import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/pages/today_page.dart';
import 'package:pocket_book/route_observer.dart';
import 'package:pocket_book/theme.dart';

void main() {
  testWidgets('敲字插入解析预览时，输入框不重建、焦点不丢', (tester) async {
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

    final field = find.byType(TextField);
    await tester.tap(field);
    await tester.pump();

    final focus = tester.widget<TextField>(field).focusNode!;
    expect(focus.hasFocus, isTrue);
    final editableBefore = tester.state<EditableTextState>(
      find.byType(EditableText),
    );

    // 第一笔会让解析预览插到输入栏前面，兄弟数量变化。
    await tester.enterText(field, '炒饭10');
    await tester.pump();
    expect(find.text('炒饭 ¥10.00'), findsOneWidget); // 预览已插入

    final editableAfter = tester.state<EditableTextState>(
      find.byType(EditableText),
    );
    expect(identical(editableBefore, editableAfter), isTrue);
    expect(focus.hasFocus, isTrue);
  });

  testWidgets('从二级页面返回时输入框不会自动聚焦', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppState(clock: () => DateTime(2026, 12, 4, 9));
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        navigatorObservers: [appRouteObserver],
        theme: buildAppTheme(AppColors.light),
        home: TodayPage(app: app),
      ),
    );
    await tester.pump();

    final field = find.byType(TextField);
    await tester.tap(field);
    await tester.pump();
    final focus = tester.widget<TextField>(field).focusNode!;
    expect(focus.hasFocus, isTrue);

    navKey.currentState!.push(
      MaterialPageRoute(builder: (_) => const Scaffold(body: Text('二级页面'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // 打开二级页面时就收掉键盘，别让它留在后台。
    expect(focus.hasFocus, isFalse);

    navKey.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // 返回首页后焦点不再被恢复，输入法不会自己弹出来。
    expect(focus.hasFocus, isFalse);
  });
}
