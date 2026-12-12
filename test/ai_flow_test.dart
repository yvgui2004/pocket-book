import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/agent/ai_client.dart';
import 'package:pocket_book/agent/ai_parser.dart';
import 'package:pocket_book/agent/key_store.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';
import 'package:pocket_book/pages/today_page.dart';
import 'package:pocket_book/theme.dart';

class FakeAiParser implements AiParser {
  final Future<List<DraftEntry>> Function(String text, DateTime today) handler;
  int calls = 0;

  FakeAiParser(this.handler);

  @override
  Future<List<DraftEntry>> parse(String text, {required DateTime today}) {
    calls++;
    return handler(text, today);
  }
}

AppState testApp() {
  var id = 0;
  return AppState(
    insert: (e) async => Entry(
      id: ++id,
      name: e.name,
      amount: e.amount,
      date: e.date,
      source: e.source,
    ),
  );
}

Widget host(AppState app, AiParser parser) => MaterialApp(
  theme: buildAppTheme(AppColors.light),
  home: TodayPage(app: app, aiParser: parser),
);

Future<void> settleAi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('可疑输入走 AI，确认后才落库', (tester) async {
    final app = testApp()..aiEnabled = true;
    final today = DateTime(app.today.year, app.today.month, app.today.day);
    final parser = FakeAiParser(
      (text, t) async => [
        DraftEntry(
          name: '火锅',
          amount: 258,
          date: t.subtract(const Duration(days: 1)),
          note: '昨天和同事吃',
          source: 'ai',
        ),
      ],
    );

    await tester.pumpWidget(host(app, parser));
    await tester.enterText(find.byType(TextField), '昨天和同事吃火锅一共258');
    await tester.pump();
    expect(find.text('AI 试试'), findsOneWidget);

    await tester.tap(find.text('AI 试试'));
    await settleAi(tester);

    expect(parser.calls, 1);
    expect(find.text('AI 理解为'), findsOneWidget);
    expect(find.text('记上 1 笔'), findsOneWidget);
    expect(app.entries, isEmpty);

    await tester.tap(find.text('记上 1 笔'));
    await settleAi(tester);

    expect(app.entries, hasLength(1));
    expect(app.entries.single.name, '火锅');
    expect(app.entries.single.source, 'ai');
    expect(app.entries.single.date, today.subtract(const Duration(days: 1)));
    expect(find.text('AI 理解为'), findsNothing);
  });

  testWidgets('取消确认不落库，输入还在', (tester) async {
    final app = testApp()..aiEnabled = true;
    final parser = FakeAiParser(
      (text, t) async => [
        DraftEntry(name: '火锅', amount: 258, date: t, source: 'ai'),
      ],
    );

    await tester.pumpWidget(host(app, parser));
    await tester.enterText(find.byType(TextField), '昨天和同事吃火锅一共258');
    await tester.pump();
    await tester.tap(find.text('AI 试试'));
    await settleAi(tester);

    await tester.tap(find.text('取消'));
    await tester.pump();

    expect(find.text('AI 理解为'), findsNothing);
    expect(app.entries, isEmpty);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '昨天和同事吃火锅一共258');
  });

  testWidgets('AI 结果与本地一致时直接记上', (tester) async {
    final app = testApp()..aiEnabled = true;
    final parser = FakeAiParser(
      (text, t) async => [
        DraftEntry(name: '今天炒饭', amount: 10, date: t, source: 'ai'),
      ],
    );

    await tester.pumpWidget(host(app, parser));
    await tester.enterText(find.byType(TextField), '今天炒饭10');
    await tester.pump();
    await tester.tap(find.text('AI 试试'));
    await settleAi(tester);

    expect(find.text('AI 理解为'), findsNothing);
    expect(app.entries, hasLength(1));
    expect(app.entries.single.name, '今天炒饭');
  });

  testWidgets('AI 失败时退回本地解析', (tester) async {
    final app = testApp()..aiEnabled = true;
    final parser = FakeAiParser(
      (text, t) async => throw const AiException('请求超时'),
    );

    await tester.pumpWidget(host(app, parser));
    await tester.enterText(find.byType(TextField), '今天炒饭10');
    await tester.pump();
    await tester.tap(find.text('AI 试试'));
    await settleAi(tester);

    expect(app.entries, hasLength(1));
    expect(app.entries.single.name, '今天炒饭');
    expect(find.textContaining('已按本地规则记上'), findsOneWidget);
  });

  testWidgets('AI 关闭时无法解析的输入不能提交', (tester) async {
    final app = testApp(); // aiEnabled 默认 false
    final parser = FakeAiParser((text, t) async => []);
    await tester.pumpWidget(host(app, parser));

    // 「昨天」单独成段，正则解析失败；AI 关闭时按钮应保持禁用。
    await tester.enterText(find.byType(TextField), '昨天 火锅258');
    await tester.pump();

    expect(find.text('AI 试试'), findsNothing);
    await tester.tap(find.text('记上'));
    await tester.pump();
    expect(parser.calls, 0);
    expect(app.entries, isEmpty);
  });

  testWidgets('未配置 Key 时不回退记错账', (tester) async {
    final app = testApp()..aiEnabled = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppColors.light),
        home: TodayPage(app: app, keyStore: MemoryKeyStore()),
      ),
    );

    await tester.enterText(find.byType(TextField), '昨天和同事吃火锅一共258');
    await tester.pump();
    await tester.tap(find.text('AI 试试'));
    await settleAi(tester);

    expect(app.entries, isEmpty);
    expect(find.textContaining('还没配置 API Key'), findsOneWidget);
  });

  testWidgets('确认卡在 320 宽下不溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = testApp()..aiEnabled = true;
    final parser = FakeAiParser(
      (text, t) async => [
        DraftEntry(
          name: '昨天和同事吃火锅',
          amount: 258,
          date: t,
          note: '昨天和同事吃火锅一共258',
          source: 'ai',
        ),
        DraftEntry(name: '奶茶', amount: 12, date: t, source: 'ai'),
      ],
    );

    await tester.pumpWidget(host(app, parser));
    await tester.enterText(find.byType(TextField), '昨天和同事吃火锅一共258');
    await tester.pump();
    await tester.tap(find.text('AI 试试'));
    await settleAi(tester);

    expect(find.text('AI 理解为'), findsOneWidget);
    expect(find.text('记上 2 笔'), findsOneWidget);
  });

  testWidgets('手工记账落库期间重复点击只提交一次', (tester) async {
    final gate = Completer<Entry>();
    var calls = 0;
    final app = AppState(
      insert: (e) {
        calls++;
        return gate.future;
      },
    );
    await tester.pumpWidget(host(app, FakeAiParser((_, _) async => [])));
    await tester.enterText(find.byType(TextField), '炒饭10');
    await tester.pump();

    await tester.tap(find.text('记上'));
    await tester.pump();
    await tester.tap(find.text('记上'), warnIfMissed: false);
    await tester.pump();

    expect(calls, 1);
    gate.complete(Entry(id: 1, name: '炒饭', amount: 10, date: app.today));
    await settleAi(tester);
    expect(app.entries, hasLength(1));
  });

  testWidgets('AI 草稿确认期间重复点击只提交一次', (tester) async {
    final gate = Completer<Entry>();
    var calls = 0;
    final app = AppState(
      insert: (e) {
        calls++;
        return gate.future;
      },
    )..aiEnabled = true;
    final parser = FakeAiParser(
      (_, today) async => [
        DraftEntry(name: '火锅', amount: 258, date: today, source: 'ai'),
      ],
    );
    await tester.pumpWidget(host(app, parser));
    await tester.enterText(find.byType(TextField), '昨天和同事吃火锅258');
    await tester.pump();
    await tester.tap(find.text('AI 试试'));
    await settleAi(tester);

    await tester.tap(find.text('记上 1 笔'));
    await tester.pump();
    await tester.tap(find.text('记上 1 笔'));
    await tester.pump();

    // 落库完成前，确认卡上的取消、编辑和删除都不能改变这组快照。
    await tester.tap(find.text('取消'));
    await tester.tap(find.text('火锅'));
    await tester.tap(find.byIcon(Icons.remove_circle_outline));
    await tester.pump();

    expect(find.text('记上 1 笔'), findsOneWidget);
    expect(find.text('修改这一笔'), findsNothing);
    expect(app.entries, isEmpty);
    expect(calls, 1);
    gate.complete(
      Entry(id: 1, name: '火锅', amount: 258, date: app.today, source: 'ai'),
    );
    await settleAi(tester);
    expect(app.entries, hasLength(1));
  });
}
