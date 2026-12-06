import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/agent/ai_parser.dart';
import 'package:pocket_book/agent/prompt.dart';
import 'package:pocket_book/models.dart';

void main() {
  final today = DateTime(2026, 12, 4);

  DraftEntry first(List<DraftEntry> drafts) => drafts.first;

  test('正常 JSON', () {
    final drafts = parseAiResponse(
      '{"items":[{"name":"火锅","amount":258,"date":"2026-12-03","note":"昨天和同事吃"}]}',
      today: today,
    );
    expect(drafts, hasLength(1));
    expect(first(drafts).name, '火锅');
    expect(first(drafts).amount, 258);
    expect(first(drafts).date, DateTime(2026, 12, 3));
    expect(first(drafts).note, '昨天和同事吃');
    expect(first(drafts).source, 'ai');
  });

  test('Markdown 代码块也能读', () {
    final drafts = parseAiResponse(
      '```json\n{"items":[{"name":"奶茶","amount":12,"date":"2026-12-04"}]}\n```',
      today: today,
    );
    expect(first(drafts).name, '奶茶');
  });

  test('前后有解释文字也能读', () {
    final drafts = parseAiResponse(
      '好的，结果如下：{"items":[{"name":"地铁","amount":4,"date":"2026-12-04"}]} 希望有帮助',
      today: today,
    );
    expect(first(drafts).name, '地铁');
  });

  test('缺日期按今天', () {
    final drafts = parseAiResponse(
      '{"items":[{"name":"午饭","amount":25}]}',
      today: today,
    );
    expect(first(drafts).date, DateTime(2026, 12, 4));
  });

  test('金额保留两位', () {
    final drafts = parseAiResponse(
      '{"items":[{"name":"菜","amount":12.346,"date":"2026-12-04"}]}',
      today: today,
    );
    expect(first(drafts).amount, 12.35);
  });

  test('备注截断到 60 字', () {
    final long = '很' * 100;
    final drafts = parseAiResponse(
      '{"items":[{"name":"菜","amount":1,"date":"2026-12-04","note":"$long"}]}',
      today: today,
    );
    expect(first(drafts).note!.runes.length, 60);
  });

  test('返现冲减后的净额正常入库', () {
    final drafts = parseAiResponse(
      '{"items":[{"name":"烤肉饭","amount":9,"date":"2026-12-04","note":"烤肉饭14元，返现5元"}]}',
      today: today,
    );
    expect(first(drafts).amount, 9);
    expect(first(drafts).note, '烤肉饭14元，返现5元');
  });

  test('解析提示词说明返现要冲减成净支出', () {
    final p = buildSystemPrompt(today);
    expect(p, contains('返现'));
    expect(p, contains('净支出'));
    expect(p, contains('"amount":9'));
  });

  group('整包校验，坏一条就整体拒绝', () {
    void expectReject(String raw) {
      expect(
        () => parseAiResponse(raw, today: today),
        throwsA(isA<AiParseException>()),
      );
    }

    test('不是 JSON', () {
      expectReject('今天花了 20 块');
    });

    test('空列表', () {
      expectReject('{"items":[]}');
    });

    test('缺少金额', () {
      expectReject('{"items":[{"name":"火锅","date":"2026-12-04"}]}');
    });

    test('金额是字符串', () {
      expectReject(
        '{"items":[{"name":"火锅","amount":"258","date":"2026-12-04"}]}',
      );
    });

    test('金额为 0 或负数', () {
      expectReject('{"items":[{"name":"火锅","amount":0,"date":"2026-12-04"}]}');
      expectReject('{"items":[{"name":"火锅","amount":-5,"date":"2026-12-04"}]}');
    });

    test('名称为空或过长', () {
      expectReject('{"items":[{"name":"  ","amount":5,"date":"2026-12-04"}]}');
      final longName = 'a' * 31;
      expectReject(
        '{"items":[{"name":"$longName","amount":5,"date":"2026-12-04"}]}',
      );
    });

    test('日期非法或超出一年', () {
      expectReject('{"items":[{"name":"火锅","amount":5,"date":"昨天"}]}');
      expectReject('{"items":[{"name":"火锅","amount":5,"date":"2024-01-01"}]}');
      expectReject('{"items":[{"name":"火锅","amount":5,"date":"2026-12-06"}]}');
    });

    test('超过 20 条', () {
      final items = List.generate(
        21,
        (i) => '{"name":"x$i","amount":1,"date":"2026-12-04"}',
      ).join(',');
      expectReject('{"items":[$items]}');
    });
  });
}
