import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/agent/tools.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';

void main() {
  AppState fixedApp() {
    final app = AppState(clock: () => DateTime(2026, 12, 4, 12));
    app.budget = 1200;
    app.entries = [
      Entry(id: 1, name: '食堂', amount: 300, date: DateTime(2026, 12, 1)),
      Entry(id: 2, name: '奶茶', amount: 20, date: DateTime(2026, 12, 3)),
      Entry(id: 3, name: '火锅', amount: 258, date: DateTime(2026, 12, 4)),
      Entry(id: 4, name: '超市', amount: 100, date: DateTime(2026, 11, 20)),
      Entry(id: 5, name: '打车', amount: 50, date: DateTime(2026, 11, 30)),
    ];
    return app;
  }

  late LedgerTools tools;
  setUp(() => tools = LedgerTools(fixedApp()));

  Map<String, dynamic> run(
    String name, [
    Map<String, dynamic> args = const {},
  ]) => tools.execute(name, args);

  test('五个工具都有定义', () {
    final names = LedgerTools.definitions
        .map((d) => (d['function'] as Map)['name'])
        .toList();
    expect(names, [
      'ledger_summary',
      'ledger_search',
      'ledger_top_names',
      'budget_status',
      'add_entries',
    ]);
  });

  group('ledger_summary', () {
    test('本月：只算本月 1 号到今天', () {
      final r = run('ledger_summary', {'range': 'this_month'});
      expect(r['from'], '2026-12-01');
      expect(r['to'], '2026-12-04');
      expect(r['total'], 578);
      expect(r['count'], 3);
      expect(r['days'], 4);
      expect(r['avg_per_day'], 144.5);
    });

    test('今天', () {
      final r = run('ledger_summary', {'range': 'today'});
      expect(r['total'], 258);
      expect(r['count'], 1);
    });

    test('本周按 1/8/15/22/29 分段', () {
      final r = run('ledger_summary', {'range': 'this_week'});
      expect(r['from'], '2026-12-01');
      expect(r['to'], '2026-12-04');
      expect(r['total'], 578);
    });

    test('上个月整月', () {
      final r = run('ledger_summary', {'range': 'last_month'});
      expect(r['from'], '2026-11-01');
      expect(r['to'], '2026-11-30');
      expect(r['total'], 150);
      expect(r['days'], 30);
    });

    test('最近 7 天含今天', () {
      final r = run('ledger_summary', {'range': 'last_7_days'});
      expect(r['from'], '2026-11-28');
      expect(r['total'], 628); // 打车 50 + 食堂 300 + 奶茶 20 + 火锅 258
      expect(r['days'], 7);
    });

    test('非法范围报错', () {
      expect(
        () => run('ledger_summary', {'range': 'this_year'}),
        throwsA(isA<ToolException>()),
      );
      expect(() => run('ledger_summary'), throwsA(isA<ToolException>()));
    });
  });

  group('ledger_search', () {
    test('按关键词查本月', () {
      final r = run('ledger_search', {'range': 'this_month', 'keyword': '奶茶'});
      expect(r['count'], 1);
      expect(r['total'], 20);
      final entries = r['entries'] as List;
      expect(entries.single['name'], '奶茶');
      expect(entries.single['date'], '2026-12-03');
    });

    test('不限关键词时按日期倒序并截断', () {
      final r = run('ledger_search', {'range': 'this_month', 'limit': 2});
      expect(r['count'], 3);
      expect(r['total'], 578);
      expect(r['truncated'], isTrue);
      final entries = r['entries'] as List;
      expect(entries, hasLength(2));
      expect(entries.first['name'], '火锅');
      expect(entries.last['name'], '奶茶');
    });

    test('limit 下限 1、上限 20', () {
      expect(
        (run('ledger_search', {'range': 'this_month', 'limit': 0})['entries']
                as List)
            .length,
        1,
      );
      expect(
        (run('ledger_search', {'range': 'this_month', 'limit': 99})['entries']
                as List)
            .length,
        3,
      );
    });

    test('关键词大小写不敏感', () {
      final r = run('ledger_search', {'range': 'this_month', 'keyword': '奶茶'});
      expect(r['count'], 1);
      expect(r['total'], 20);
    });
  });

  test('ledger_top_names 按名称汇总并排序', () {
    final r = run('ledger_top_names', {'range': 'this_month', 'limit': 2});
    final names = r['names'] as List;
    expect(names, hasLength(2));
    expect(names.first['name'], '食堂');
    expect(names.first['total'], 300);
    expect(names.first['count'], 1);
    expect(names.last['name'], '火锅');
    expect(names.last['total'], 258);
  });

  test('ledger_top_names 上个月', () {
    final names =
        run('ledger_top_names', {'range': 'last_month'})['names'] as List;
    expect(names.first['name'], '超市');
    expect(names.last['name'], '打车');
  });

  test('budget_status 返回本月和本周额度', () {
    final r = run('budget_status');
    expect(r['budget'], 1200);
    expect(r['month_total'], 578);
    expect(r['month_remain'], 622);
    expect(r['days_left'], 28);
    expect(r['daily'], 22.21);
    expect(r['week_from'], '2026-12-01');
    expect(r['week_to'], '2026-12-07');
    expect(r['week_total'], 578);
    expect(r['week_base'], closeTo(270.97, 0.01));
    expect(r['week_remain'], closeTo(-307.03, 0.01));
    expect(r['week_days_left'], 4);
  });

  test('未知工具报错', () {
    expect(() => run('drop_table'), throwsA(isA<ToolException>()));
  });

  group('add_entries 只起草，不落库', () {
    test('两条草稿：校验通过、日期归一', () {
      final app = fixedApp();
      final tools = LedgerTools(app);
      final before = app.entries.length;

      final r = tools.execute('add_entries', {
        'entries': [
          {'name': '奶茶', 'amount': 15.126, 'date': '2026-12-03', 'note': '下午'},
          {'name': '地铁', 'amount': 4},
        ],
      });

      expect(r['status'], 'pending_confirmation');
      expect(r['count'], 2);
      expect(tools.pending, hasLength(2));
      expect(tools.pending.first.name, '奶茶');
      expect(tools.pending.first.amount, 15.13);
      expect(tools.pending.first.date, DateTime(2026, 12, 3));
      expect(tools.pending.first.note, '下午');
      expect(tools.pending.first.source, 'ai');
      expect(tools.pending.last.date, DateTime(2026, 12, 4));
      expect(app.entries.length, before);
    });

    test('坏一条整组拒绝', () {
      final tools = LedgerTools(fixedApp());
      void rejects(List<Map<String, dynamic>> entries) {
        expect(
          () => tools.execute('add_entries', {'entries': entries}),
          throwsA(isA<ToolException>()),
        );
        expect(tools.pending, isEmpty);
      }

      rejects([
        {'name': '', 'amount': 10},
      ]);
      rejects([
        {'name': '奶茶', 'amount': 0},
      ]);
      rejects([
        {'name': '奶茶', 'amount': 1000001},
      ]);
      rejects([
        {'name': '奶茶', 'amount': 10, 'date': '2027-01-01'},
      ]);
      rejects([
        {'name': '奶茶', 'amount': 10, 'date': '2025-01-01'},
      ]);
      rejects([
        {'name': '奶茶', 'amount': 10, 'date': '2026-02-30'},
      ]);
      rejects([
        for (var i = 0; i < 6; i++) {'name': '奶茶', 'amount': 1},
      ]);
    });

    test('已有草稿时拒绝第二组', () {
      final tools = LedgerTools(fixedApp());
      tools.execute('add_entries', {
        'entries': [
          {'name': '奶茶', 'amount': 10},
        ],
      });
      expect(
        () => tools.execute('add_entries', {
          'entries': [
            {'name': '地铁', 'amount': 4},
          ],
        }),
        throwsA(isA<ToolException>()),
      );
      expect(tools.pending, hasLength(1));
    });
  });
}
