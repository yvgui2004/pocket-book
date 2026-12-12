import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pocket_book/agent/ai_client.dart';
import 'package:pocket_book/agent/ai_config.dart';
import 'package:pocket_book/agent/ask_agent.dart';
import 'package:pocket_book/agent/key_store.dart';
import 'package:pocket_book/agent/tools.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';
import 'package:pocket_book/pages/ask_page.dart';
import 'package:pocket_book/pages/today_page.dart';
import 'package:pocket_book/theme.dart';

class FakeAgent extends AskAgent {
  final Future<AskAnswer> Function(String question) handler;
  String? lastQuestion;
  int calls = 0;

  FakeAgent(this.handler)
    : super(
        client: AiClient(
          httpClient: MockClient((_) async => http.Response('{}', 500)),
        ),
      );

  @override
  Future<AskAnswer> ask({
    required String question,
    required AiConfig config,
    required String apiKey,
    required LedgerTools tools,
    int maxRounds = 3,
  }) {
    calls++;
    lastQuestion = question;
    return handler(question);
  }
}

// 预置条目用 1、2，新插入的 id 从 100 起，避免撤销时误删预置条目。
var _nextId = 100;

AppState testApp({bool aiEnabled = true}) {
  final app = AppState(
    clock: () => DateTime(2026, 12, 4, 12),
    insert: (e) async => Entry(
      id: ++_nextId,
      name: e.name,
      amount: e.amount,
      date: e.date,
      source: e.source,
    ),
    deleteEntry: (_) async {},
    saveSetting: (_, _) async {},
  );
  app.aiEnabled = aiEnabled;
  app.budget = 1200;
  app.entries = [
    Entry(id: 1, name: '食堂', amount: 300, date: DateTime(2026, 12, 1)),
    Entry(id: 2, name: '奶茶', amount: 20, date: DateTime(2026, 12, 3)),
  ];
  return app;
}

Widget host(Widget page) =>
    MaterialApp(theme: buildAppTheme(AppColors.light), home: page);

Future<void> pumpAsk(
  WidgetTester tester,
  AppState app, {
  AskAgent? agent,
  KeyStore? keyStore,
}) async {
  tester.view.physicalSize = const Size(360, 760);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    host(
      AskPage(
        app: app,
        agent: agent,
        keyStore: keyStore ?? MemoryKeyStore('test-key'),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('输入问题，显示回答和查了几次', (tester) async {
    final app = testApp();
    final agent = FakeAgent(
      (q) async => const AskAnswer('本月共 ¥320.00，主要在食堂。', [
        ToolRun('ledger_summary', {'total': 320}),
      ]),
    );
    await pumpAsk(tester, app, agent: agent);

    await tester.enterText(find.byType(TextField), '这个月花了多少');
    await tester.pump();
    await tester.tap(find.byTooltip('查一下'));
    await tester.pumpAndSettle();

    expect(agent.calls, 1);
    expect(agent.lastQuestion, '这个月花了多少');
    expect(find.text('本月共 ¥320.00，主要在食堂。'), findsOneWidget);
    expect(find.textContaining('查了 1 次'), findsOneWidget);
    expect(find.textContaining('汇总'), findsOneWidget);
  });

  testWidgets('等待回答时显示正在思考', (tester) async {
    final app = testApp();
    final gate = Completer<AskAnswer>();
    final agent = FakeAgent((_) => gate.future);
    await pumpAsk(tester, app, agent: agent);

    await tester.enterText(find.byType(TextField), '这个月花了多少');
    await tester.pump();

    // 提交按钮是一个勾，不再是一行文字。
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.text('查一下'), findsNothing);

    await tester.tap(find.byTooltip('查一下'));
    await tester.pump();

    expect(find.text('正在思考…'), findsOneWidget);
    expect(find.text('正在查账…'), findsNothing);

    gate.complete(const AskAnswer('本月共 ¥320.00。', []));
    await tester.pumpAndSettle();

    expect(find.text('正在思考…'), findsNothing);
    expect(find.text('本月共 ¥320.00。'), findsOneWidget);
  });

  testWidgets('点建议问题直接查', (tester) async {
    final app = testApp();
    final agent = FakeAgent((q) async => AskAnswer('本周还剩 ¥600。', const []));
    await pumpAsk(tester, app, agent: agent);

    await tester.tap(find.text('本周还剩多少'));
    await tester.pumpAndSettle();

    expect(agent.lastQuestion, '本周还剩多少');
    expect(find.text('本周还剩 ¥600。'), findsOneWidget);
  });

  testWidgets('没开 AI 时给出设置入口', (tester) async {
    final app = testApp(aiEnabled: false);
    await pumpAsk(
      tester,
      app,
      agent: FakeAgent((_) async => const AskAnswer('x', [])),
    );

    expect(find.text('AI 理解还没打开'), findsOneWidget);
    expect(find.text('去设置'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('没有 Key 时提示去填', (tester) async {
    final app = testApp();
    final agent = FakeAgent((_) async => const AskAnswer('不该被调用', []));
    await pumpAsk(tester, app, agent: agent, keyStore: MemoryKeyStore());

    await tester.enterText(find.byType(TextField), '这个月花了多少');
    await tester.pump();
    await tester.tap(find.byTooltip('查一下'));
    await tester.pumpAndSettle();

    expect(agent.calls, 0);
    expect(find.textContaining('API Key'), findsOneWidget);
    expect(find.text('去设置 →'), findsOneWidget);
  });

  testWidgets('AI 起草记账，确认后才落库', (tester) async {
    final app = testApp();
    final agent = FakeAgent(
      (q) async => AskAnswer(
        '已经准备好 1 笔，确认后才会记上。',
        const [
          ToolRun('add_entries', {'status': 'pending_confirmation'}),
        ],
        [
          DraftEntry(
            name: '奶茶',
            amount: 15,
            date: DateTime(2026, 12, 4),
            source: 'ai',
          ),
        ],
      ),
    );
    final before = app.entries.length;
    await pumpAsk(tester, app, agent: agent);

    await tester.tap(find.text('记一笔 20 元奶茶'));
    await tester.pumpAndSettle();

    expect(find.text('AI 起草'), findsOneWidget);
    expect(find.text('记上 1 笔'), findsOneWidget);
    expect(app.entries, hasLength(before));

    await tester.tap(find.text('记上 1 笔'));
    await tester.pumpAndSettle();

    expect(app.entries, hasLength(before + 1));
    expect(app.entries.last.name, '奶茶');
    expect(app.entries.last.source, 'ai');
    expect(find.textContaining('已记上 1 笔'), findsOneWidget);
    expect(find.text('记上 1 笔'), findsNothing);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();

    expect(app.entries, hasLength(before));
    expect(find.textContaining('已记上 1 笔'), findsNothing);
    expect(find.text('已撤销 1 笔'), findsOneWidget);
  });

  testWidgets('问过的记录留在最近问过里', (tester) async {
    final app = testApp();
    final agent = FakeAgent((q) async => AskAnswer('本月共 ¥320.00。', const []));
    await pumpAsk(tester, app, agent: agent);

    await tester.enterText(find.byType(TextField), '这个月花了多少');
    await tester.pump();
    await tester.tap(find.byTooltip('查一下'));
    await tester.pumpAndSettle();

    expect(app.askHistory, hasLength(1));
    expect(app.askHistory.single.question, '这个月花了多少');

    // 重新打开页面，历史仍在。
    await tester.pumpWidget(
      host(
        AskPage(
          key: const ValueKey('reopen'),
          app: app,
          agent: agent,
          keyStore: MemoryKeyStore('test-key'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('最近问过'), findsOneWidget);
    expect(find.textContaining('本月共 ¥320.00'), findsWidgets);

    await tester.tap(find.text('清空'));
    await tester.pumpAndSettle();

    expect(app.askHistory, isEmpty);
    expect(find.text('最近问过'), findsNothing);
  });

  testWidgets('今日页入口能打开问账本', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final app = testApp(aiEnabled: false);

    await tester.pumpWidget(host(TodayPage(app: app)));
    await tester.pump();
    await tester.tap(find.byTooltip('问账本'));
    await tester.pumpAndSettle();

    expect(find.text('AI 理解还没打开'), findsOneWidget);
  });

  testWidgets('问账本确认期间重复点击只提交一次', (tester) async {
    final gate = Completer<Entry>();
    var calls = 0;
    final app = testApp();
    final delayedApp = AppState(
      clock: () => DateTime(2026, 12, 4, 12),
      insert: (e) {
        calls++;
        return gate.future;
      },
      saveSetting: (_, _) async {},
    )..aiEnabled = true;
    delayedApp.entries = List.of(app.entries);
    final agent = FakeAgent(
      (_) async => AskAnswer('已经准备好。', const [], [
        DraftEntry(
          name: '奶茶',
          amount: 15,
          date: DateTime(2026, 12, 4),
          source: 'ai',
        ),
      ]),
    );
    await pumpAsk(tester, delayedApp, agent: agent);
    await tester.tap(find.text('记一笔 20 元奶茶'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('记上 1 笔'));
    await tester.pump();
    await tester.tap(find.text('记上 1 笔'));
    await tester.pump();

    await tester.tap(find.text('取消'));
    await tester.tap(find.text('奶茶'));
    await tester.tap(find.byIcon(Icons.remove_circle_outline));
    await tester.pump();

    expect(find.text('记上 1 笔'), findsOneWidget);
    expect(find.text('修改这一笔'), findsNothing);
    expect(delayedApp.entries, hasLength(2));
    expect(calls, 1);
    gate.complete(
      Entry(
        id: 100,
        name: '奶茶',
        amount: 15,
        date: DateTime(2026, 12, 4),
        source: 'ai',
      ),
    );
    await tester.pumpAndSettle();
    expect(delayedApp.entries, hasLength(3));
  });

  testWidgets('只有一条草稿时连续点删除不会越界', (tester) async {
    final app = testApp();
    final agent = FakeAgent(
      (_) async => AskAnswer('已经准备好。', const [], [
        DraftEntry(
          name: '奶茶',
          amount: 15,
          date: DateTime(2026, 12, 4),
          source: 'ai',
        ),
      ]),
    );
    await pumpAsk(tester, app, agent: agent);
    await tester.tap(find.text('记一笔 20 元奶茶'));
    await tester.pumpAndSettle();
    expect(find.text('记上 1 笔'), findsOneWidget);

    // 同一帧内第二次点击仍指向已删除的第 0 行。
    await tester.tap(find.byIcon(Icons.remove_circle_outline));
    await tester.tap(find.byIcon(Icons.remove_circle_outline));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('记上 1 笔'), findsNothing);
    expect(app.entries, hasLength(2));
  });

  testWidgets('撤销按钮连续点击只删一次', (tester) async {
    final gate = Completer<void>();
    var deletes = 0;
    final app = AppState(
      clock: () => DateTime(2026, 12, 4, 12),
      insert: (e) async => Entry(
        id: ++_nextId,
        name: e.name,
        amount: e.amount,
        date: e.date,
        source: e.source,
      ),
      deleteEntry: (_) {
        deletes++;
        return gate.future;
      },
      saveSetting: (_, _) async {},
    )..aiEnabled = true;
    app.entries = [
      Entry(id: 1, name: '食堂', amount: 300, date: DateTime(2026, 12, 1)),
      Entry(id: 2, name: '奶茶', amount: 20, date: DateTime(2026, 12, 3)),
    ];
    final agent = FakeAgent(
      (_) async => AskAnswer('已经准备好。', const [], [
        DraftEntry(
          name: '奶茶',
          amount: 15,
          date: DateTime(2026, 12, 4),
          source: 'ai',
        ),
      ]),
    );
    await pumpAsk(tester, app, agent: agent);
    await tester.tap(find.text('记一笔 20 元奶茶'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记上 1 笔'));
    await tester.pumpAndSettle();
    expect(app.entries, hasLength(3));

    await tester.tap(find.text('撤销'));
    await tester.tap(find.text('撤销'));
    await tester.pump();

    expect(deletes, 1);
    gate.complete();
    await tester.pumpAndSettle();
    expect(app.entries, hasLength(2));
  });
}
