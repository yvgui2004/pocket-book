import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';
import 'package:pocket_book/pages/today_page.dart';
import 'package:pocket_book/theme.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  test('浅色与深色的关键文字配对都达到 4.5:1', () {
    const light = AppColors.light;
    expect(contrast(light.sub, light.bg), greaterThanOrEqualTo(4.5));
    expect(contrast(light.sub, light.surface), greaterThanOrEqualTo(4.5));
    expect(
      contrast(light.accentStrong, light.accentSoft),
      greaterThanOrEqualTo(4.5),
    );
    expect(contrast(light.warn, light.warnSoft), greaterThanOrEqualTo(4.5));
    expect(
      contrast(Colors.white, light.accentStrong),
      greaterThanOrEqualTo(4.5),
    );

    const dark = AppColors.dark;
    expect(contrast(dark.sub, dark.bg), greaterThanOrEqualTo(4.5));
    expect(contrast(dark.sub, dark.surface), greaterThanOrEqualTo(4.5));
    expect(
      contrast(dark.accentStrong, dark.accentSoft),
      greaterThanOrEqualTo(4.5),
    );
    expect(contrast(dark.warn, dark.warnSoft), greaterThanOrEqualTo(4.5));
    expect(contrast(dark.bg, dark.accentStrong), greaterThanOrEqualTo(4.5));
  });

  testWidgets('系统字号与 App 字号相乘，并封顶 1.6', (tester) async {
    late TextScaler scaler;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
        child: Builder(
          builder: (context) {
            scaler = appTextScaler(context, 1.3);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(scaler.scale(14), closeTo(14 * 1.6, 0.001));

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.0)),
        child: Builder(
          builder: (context) {
            scaler = appTextScaler(context, 1.3);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(scaler.scale(14), closeTo(14 * 1.3, 0.001));
  });

  testWidgets('今日页主要触控目标至少 48dp', (tester) async {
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

    Size target(IconData icon) => tester.getSize(
      find.ancestor(of: find.byIcon(icon), matching: find.byType(IconButton)),
    );

    expect(target(Icons.tune_rounded).width, greaterThanOrEqualTo(48));
    expect(target(Icons.tune_rounded).height, greaterThanOrEqualTo(48));
    expect(
      tester
          .getSize(
            find.ancestor(
              of: find.byTooltip('删除这条记录'),
              matching: find.byType(IconButton),
            ),
          )
          .height,
      greaterThanOrEqualTo(48),
    );
    expect(tester.getSize(find.byType(TextField)).height, 48);
    expect(tester.getSize(find.byType(FilledButton)).height, 48);
  });
}
