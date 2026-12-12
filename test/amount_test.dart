import 'package:material_ui/material_ui.dart';
import 'package:pocket_book/amount.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';
import 'package:pocket_book/pages/settings_page.dart';
import 'package:pocket_book/parser.dart';
import 'package:pocket_book/theme.dart';
import 'package:pocket_book/widgets/draft_confirm_card.dart';

void main() {
  group('所有金额入口使用同一分精度和范围', () {
    test('手工输入归一到分', () {
      final item = parseInput('奶茶1.005').single;
      expect(item.ok, isTrue);
      expect(item.amount, 1.01);
    });

    test('低于半分的十进制文本不能进位', () {
      expect(parseAmount('1.0049999999'), 1.00);
      expect(parseAmount('1.005'), 1.01);
    });

    test('低于半分的正数舍入为零后拒绝', () {
      expect(parseAmount('0.0049999999'), isNull);
    });

    test('文本超上限在 double 转换前拒绝', () {
      expect(parseAmount('1000000.00000000001'), isNull);
    });

    test('手工输入拒绝非有限值、超上限和归一后为零', () {
      expect(parseInput('奶茶${'9' * 400}').single.ok, isFalse);
      expect(parseInput('奶茶1000001').single.ok, isFalse);
      expect(parseInput('奶茶0.001').single.ok, isFalse);
    });

    test('预算 setter 同样归一并拒绝非有限值', () async {
      final app = AppState(saveSetting: (_, _) async {});
      await app.setBudget(12.345);
      expect(app.budget, 12.35);
      await expectLater(app.setBudget(double.infinity), throwsArgumentError);
      expect(app.budget, 12.35);
    });
  });

  testWidgets('草稿编辑归一到分并拒绝 Infinity', (tester) async {
    DraftEntry? result;
    final draft = DraftEntry(
      name: '奶茶',
      amount: 10,
      date: DateTime(2026, 12, 4),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              result = await DraftEditDialog.show(context, draft);
            },
            child: const Text('打开'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(1), '1.005');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(result?.amount, 1.01);

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(1), 'Infinity');
    await tester.tap(find.text('保存'));
    await tester.pump();
    expect(find.text('修改这一笔'), findsOneWidget);
    expect(result?.amount, 1.01);
  });

  testWidgets('预算弹窗拒绝 Infinity', (tester) async {
    final app = AppState(saveSetting: (_, _) async {})..budget = 1200;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppColors.light),
        home: SettingsPage(app: app),
      ),
    );
    await tester.tap(find.text('每月预算'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Infinity');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(app.budget, 1200);
  });
}
