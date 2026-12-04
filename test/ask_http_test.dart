import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_book/agent/ai_config.dart';
import 'package:pocket_book/agent/ask_agent.dart';
import 'package:pocket_book/agent/tools.dart';
import 'package:pocket_book/app_state.dart';
import 'package:pocket_book/models.dart';

/// 真起一个 HTTP 服务，走真实 socket 验证工具循环和协议序列化。
void main() {
  late HttpServer server;
  late int requests;

  setUp(() async {
    requests = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      requests++;
      final raw = await utf8.decoder.bind(req).join();
      final body = jsonDecode(raw) as Map<String, dynamic>;
      final messages = body['messages'] as List;

      Map<String, dynamic> message;
      final toolMessage = messages.lastWhere(
        (m) => m is Map && m['role'] == 'tool',
        orElse: () => null,
      );
      if (toolMessage == null) {
        message = {
          'role': 'assistant',
          'content': null,
          'tool_calls': [
            {
              'id': 'call_1',
              'type': 'function',
              'function': {
                'name': 'ledger_summary',
                'arguments': '{"range":"this_month"}',
              },
            },
          ],
        };
      } else {
        final data =
            jsonDecode((toolMessage as Map)['content'] as String) as Map;
        final total = (data['total'] as num).toStringAsFixed(2);
        message = {
          'role': 'assistant',
          'content': '本月共 ¥$total，${data['count']} 笔。',
        };
      }

      req.response
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'choices': [
              {'message': message},
            ],
          }),
        );
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test('真实 HTTP：选工具、本地执行、再回答', () async {
    final app = AppState(clock: () => DateTime(2026, 12, 4, 12));
    app.budget = 1200;
    app.entries = [
      Entry(id: 1, name: '食堂', amount: 300, date: DateTime(2026, 12, 1)),
      Entry(id: 2, name: '奶茶', amount: 20, date: DateTime(2026, 12, 3)),
    ];

    final answer = await AskAgent().ask(
      question: '这个月花了多少',
      config: AiConfig(
        provider: 'custom',
        baseUrl: 'http://127.0.0.1:${server.port}/v1',
        model: 'mock',
      ),
      apiKey: 'test-key',
      tools: LedgerTools(app),
    );

    expect(requests, 2);
    expect(answer.text, '本月共 ¥320.00，2 笔。');
    expect(answer.runs, hasLength(1));
    expect(answer.runs.single.name, 'ledger_summary');
    expect(answer.runs.single.result['total'], 320);
    expect(answer.runs.single.result['count'], 2);
  });
}
